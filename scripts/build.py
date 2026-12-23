"""Build the Medicare Part D spending database and export clean tables.

Usage:  python3 scripts/build.py > results/query_results.txt   (run from the project folder)

1. Reads the official CMS "Medicare Part D Spending by Drug" CSV in data/raw/cms/ (one file).
2. Reshapes it from one column per year into one row per drug, manufacturer and year.
3. Loads it with data/raw/drug_classes.csv, negotiated_drugs.csv and assumptions.csv into SQLite,
   creates the views in sql/, runs every question in sql/03_questions.sql and
   writes the dashboard tables to data/clean/.

Python 3 standard library only, nothing to install.
"""
import csv
import hashlib
import re
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW, CLEAN, SQL = ROOT / "data" / "raw", ROOT / "data" / "clean", ROOT / "sql"
DB = ROOT / "medicare_drug_spending.db"

# CMS column prefix -> drug_spending column. The year is the 4-digit suffix, e.g. Tot_Spndng_2024.
YEAR_FIELDS = {
    "Tot_Spndng": "total_spending",
    "Tot_Dsg_Unts": "total_dosage_units",
    "Tot_Clms": "total_claims",
    "Tot_Benes": "total_beneficiaries",
    "Avg_Spnd_Per_Dsg_Unt_Wghtd": "avg_spend_per_unit",
    "Avg_Spnd_Per_Clm": "avg_spend_per_claim",
    "Avg_Spnd_Per_Bene": "avg_spend_per_bene",
    "Outlier_Flag": "outlier_flag",
}
ID_FIELDS = {"Brnd_Name": "brand_name", "Gnrc_Name": "generic_name",
             "Tot_Mftr": "manufacturer_count", "Mftr_Name": "manufacturer"}


def number(text):
    text = (text or "").strip().replace(",", "").replace("$", "")
    return float(text) if text else None


def find_cms_file():
    files = sorted((RAW / "cms").glob("*.csv"))
    if len(files) != 1:
        raise SystemExit(f"Put exactly one CMS Part D Spending by Drug CSV in data/raw/cms/ (found {len(files)}).")
    return files[0]


def load_cms(con, path):
    with open(path, newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        header = [h.strip() for h in reader.fieldnames]
        reader.fieldnames = header
        missing = [c for c in ID_FIELDS if c not in header]
        if missing:
            raise SystemExit(f"Unexpected file layout, missing columns: {missing}")
        years = sorted({int(m.group(1)) for h in header if (m := re.fullmatch(r"Tot_Spndng_(\d{4})", h))})
        if not years:
            raise SystemExit("No Tot_Spndng_<year> columns found.")
        rows, source_rows = [], 0
        for r in reader:
            source_rows += 1
            ids = {v: (r[k] or "").strip() for k, v in ID_FIELDS.items()}
            ids["manufacturer_count"] = number(ids["manufacturer_count"])
            for y in years:
                vals = {col: number(r.get(f"{pre}_{y}")) for pre, col in YEAR_FIELDS.items()}
                if vals["total_spending"] is None:
                    continue  # drug not in Part D that year
                rows.append({**ids, "year": y, **vals})
    cols = list(rows[0].keys())
    con.executemany(
        f"INSERT INTO drug_spending ({','.join(cols)}) VALUES ({','.join('?' * len(cols))})",
        [[row[c] for c in cols] for row in rows])
    sha = hashlib.sha256(path.read_bytes()).hexdigest()
    con.execute("INSERT INTO source_file VALUES (?,?,?,?,?,?)",
                (path.name, sha, source_rows, years[0], years[-1],
                 datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")))
    return source_rows, years


def load_csv(con, table, fname):
    with open(RAW / fname, newline="") as f:
        rows = list(csv.DictReader(f))
    cols = list(rows[0].keys())
    con.executemany(f"INSERT INTO {table} ({','.join(cols)}) VALUES ({','.join('?' * len(cols))})",
                    [[r[c] for c in cols] for r in rows])


def export(con, query, fname):
    cur = con.execute(query)
    with open(CLEAN / fname, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow([d[0] for d in cur.description])
        w.writerows(cur.fetchall())


def main():
    DB.unlink(missing_ok=True)
    CLEAN.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(DB)
    con.executescript((SQL / "01_schema.sql").read_text())
    path = find_cms_file()
    source_rows, years = load_cms(con, path)
    load_csv(con, "drug_classes", "drug_classes.csv")
    load_csv(con, "assumptions", "assumptions.csv")
    load_csv(con, "negotiated_drugs", "negotiated_drugs.csv")
    con.executescript((SQL / "02_views.sql").read_text())
    con.commit()

    # Data checks.
    sha = con.execute("SELECT sha256 FROM source_file").fetchone()[0]
    print(f"Source file: {path.name}\nSHA-256: {sha}\nRows in file: {source_rows}\nYears: {years[0]}-{years[-1]}")
    overall = con.execute("SELECT COUNT(*) FROM drug_spending WHERE manufacturer = 'Overall'").fetchone()[0]
    assert overall > 0, "no 'Overall' rows: check the Mftr_Name column"
    # Each 'Overall' row should equal the sum of its manufacturer rows.
    mismatches = con.execute("""
        SELECT COUNT(*) FROM (
            SELECT o.brand_name, o.generic_name, o.year, o.total_spending,
                   SUM(m.total_spending) AS parts
            FROM drug_spending o
            JOIN drug_spending m ON m.brand_name = o.brand_name AND m.generic_name = o.generic_name
                                AND m.year = o.year AND m.manufacturer <> 'Overall'
            WHERE o.manufacturer = 'Overall'
            GROUP BY o.brand_name, o.generic_name, o.year, o.total_spending
            HAVING ABS(o.total_spending - parts) > 1)""").fetchone()[0]
    print(f"'Overall' rows that don't equal the sum of their manufacturers (more than $1 off): {mismatches}")
    unclassified = con.execute("SELECT COUNT(*) FROM v_drug_class WHERE drug_class = 'Other'").fetchone()[0]
    print(f"Drugs outside the named classes ('Other'): {unclassified}")

    export(con, "SELECT * FROM v_drug_year ORDER BY year, total_spending DESC", "drug_year.csv")
    export(con, "SELECT * FROM v_drug_growth ORDER BY spend_change DESC", "drug_growth.csv")
    export(con, "SELECT * FROM v_class_year ORDER BY drug_class, year", "class_year.csv")
    export(con, "SELECT * FROM v_class_growth ORDER BY spend_change DESC", "class_growth.csv")
    export(con, "SELECT * FROM v_glp1_year ORDER BY brand_name, year", "glp1_year.csv")
    export(con, "SELECT * FROM v_manufacturer_year ORDER BY year, total_spending DESC", "manufacturer_year.csv")
    export(con, "SELECT * FROM v_part_d_year ORDER BY year", "part_d_year.csv")
    export(con, "SELECT * FROM v_negotiated ORDER BY total_spending DESC", "negotiated_drugs_latest_year.csv")

    for i, stmt in enumerate(s for s in (SQL / "03_questions.sql").read_text().split(";") if "SELECT" in s):
        cur = con.execute(stmt)
        print(f"\n--- Q{i + 1} ---")
        print(" | ".join(d[0] for d in cur.description))
        for row in cur.fetchall():
            print(" | ".join(str(v) for v in row))
    con.close()


if __name__ == "__main__":
    main()
