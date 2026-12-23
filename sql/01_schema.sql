-- Medicare Part D spending by drug
-- Schema. Written for SQLite; uses standard SQL so it ports to SQL Server or Postgres with small changes.
-- The official CMS file is "wide" (one column per year). scripts/build.py reshapes it into
-- drug_spending below: one row per drug, manufacturer and year.

DROP TABLE IF EXISTS drug_spending;
CREATE TABLE drug_spending (
    brand_name             TEXT NOT NULL,
    generic_name           TEXT NOT NULL,
    manufacturer           TEXT NOT NULL,   -- 'Overall' = all manufacturers of this brand/generic combined
    manufacturer_count     INTEGER,         -- Tot_Mftr: manufacturers selling this brand/generic
    year                   INTEGER NOT NULL,
    total_spending         REAL,            -- gross drug cost, before manufacturer rebates
    total_dosage_units     REAL,
    total_claims           REAL,
    total_beneficiaries    REAL,            -- suppressed by CMS when fewer than 11
    avg_spend_per_unit     REAL,            -- CMS weighted average spending per dosage unit
    avg_spend_per_claim    REAL,
    avg_spend_per_bene     REAL,
    outlier_flag           INTEGER,         -- CMS flag for an unusual per-unit value
    PRIMARY KEY (brand_name, generic_name, manufacturer, year)
);

DROP TABLE IF EXISTS drug_classes;
CREATE TABLE drug_classes (
    drug_class     TEXT NOT NULL,
    match_pattern  TEXT NOT NULL,   -- matched against the lower-case generic name
    priority       INTEGER NOT NULL,-- lowest number wins when a combination drug matches two classes
    note           TEXT
);

-- Drugs CMS selected for Medicare price negotiation, and the year the negotiated price starts.
DROP TABLE IF EXISTS negotiated_drugs;
CREATE TABLE negotiated_drugs (
    brand_pattern          TEXT NOT NULL,   -- matched against the lower-case brand name
    price_effective_year   INTEGER NOT NULL,
    selected_drug          TEXT NOT NULL
);

DROP TABLE IF EXISTS assumptions;
CREATE TABLE assumptions (
    assumption  TEXT PRIMARY KEY,
    value       REAL NOT NULL,
    note        TEXT
);

-- Which official file the database was built from (filled by build.py).
DROP TABLE IF EXISTS source_file;
CREATE TABLE source_file (
    file_name   TEXT,
    sha256      TEXT,
    row_count   INTEGER,
    first_year  INTEGER,
    last_year   INTEGER,
    loaded_at   TEXT
);
