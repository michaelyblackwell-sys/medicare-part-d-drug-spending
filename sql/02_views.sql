-- Analysis views. Run after 01_schema.sql and loading the data.
-- All dollar figures are CMS gross drug costs: what Part D plans and enrollees paid at the
-- pharmacy, before the rebates manufacturers pay back. Net cost is lower, by an amount CMS
-- doesn't publish per drug.

-- 0. Settings.
DROP VIEW IF EXISTS v_params;
CREATE VIEW v_params AS
SELECT
    (SELECT MIN(year) FROM drug_spending) AS first_year,
    (SELECT MAX(year) FROM drug_spending) AS last_year,
    MAX(CASE WHEN assumption = 'top_n_drugs'                  THEN value END) AS top_n,
    MAX(CASE WHEN assumption = 'min_spending_for_growth_list' THEN value END) AS min_spend,
    MAX(CASE WHEN assumption = 'price_driven_threshold'       THEN value END) AS driver_threshold
FROM assumptions;

-- 1. Drug class for each brand/generic. Combination drugs take the class with the lowest
--    priority number (so an SGLT2 + DPP-4 combo counts as SGLT2). Anything unmatched is 'Other'.
DROP VIEW IF EXISTS v_drug_class;
CREATE VIEW v_drug_class AS
WITH drugs AS (
    SELECT DISTINCT brand_name, generic_name FROM drug_spending
),
matches AS (
    SELECT d.brand_name, d.generic_name, c.drug_class, c.priority,
           ROW_NUMBER() OVER (PARTITION BY d.brand_name, d.generic_name ORDER BY c.priority) AS rn
    FROM drugs d
    JOIN drug_classes c ON LOWER(d.generic_name) LIKE '%' || c.match_pattern || '%'
)
SELECT d.brand_name, d.generic_name,
       COALESCE(m.drug_class, 'Other') AS drug_class,
       CASE WHEN m.drug_class = 'GLP-1 / GIP-GLP-1' THEN 1 ELSE 0 END AS is_glp1
FROM drugs d
LEFT JOIN matches m ON m.brand_name = d.brand_name AND m.generic_name = d.generic_name AND m.rn = 1;

-- 2. One row per drug per year, all manufacturers combined, with its class and share of
--    total Part D spending that year.
DROP VIEW IF EXISTS v_drug_year;
CREATE VIEW v_drug_year AS
WITH yr AS (
    SELECT year, SUM(total_spending) AS all_drugs_spending
    FROM drug_spending WHERE manufacturer = 'Overall' GROUP BY year
)
SELECT s.brand_name, s.generic_name, c.drug_class, c.is_glp1, s.year,
       s.manufacturer_count, s.total_spending, s.total_dosage_units, s.total_claims,
       s.total_beneficiaries, s.avg_spend_per_unit, s.avg_spend_per_claim, s.avg_spend_per_bene,
       s.outlier_flag,
       ROUND(s.total_spending / yr.all_drugs_spending, 5) AS share_of_part_d
FROM drug_spending s
JOIN v_drug_class c USING (brand_name, generic_name)
JOIN yr USING (year)
WHERE s.manufacturer = 'Overall';

-- 3. Growth from the first to the last year, split into a volume effect and a price effect.
--    Price = spending per dosage unit, computed from the totals so the two parts add up exactly:
--      volume effect = (units now - units then) x price then
--      price effect  = (price now - price then) x units now
--    Drugs with no spending in the first year are 'New since <first year>'.
DROP VIEW IF EXISTS v_drug_growth;
CREATE VIEW v_drug_growth AS
WITH p AS (SELECT * FROM v_params),
ends AS (
    SELECT d.brand_name, d.generic_name, d.drug_class, d.is_glp1,
           MAX(CASE WHEN d.year = p.first_year THEN d.total_spending END)     AS spend_first,
           MAX(CASE WHEN d.year = p.last_year  THEN d.total_spending END)     AS spend_last,
           MAX(CASE WHEN d.year = p.first_year THEN d.total_dosage_units END) AS units_first,
           MAX(CASE WHEN d.year = p.last_year  THEN d.total_dosage_units END) AS units_last,
           MAX(CASE WHEN d.year = p.first_year THEN d.total_claims END)       AS claims_first,
           MAX(CASE WHEN d.year = p.last_year  THEN d.total_claims END)       AS claims_last,
           MAX(CASE WHEN d.year = p.first_year THEN d.total_beneficiaries END) AS benes_first,
           MAX(CASE WHEN d.year = p.last_year  THEN d.total_beneficiaries END) AS benes_last
    FROM v_drug_year d CROSS JOIN p
    GROUP BY d.brand_name, d.generic_name, d.drug_class, d.is_glp1
),
calc AS (
    SELECT e.*,
           COALESCE(spend_last, 0) - COALESCE(spend_first, 0) AS spend_change,
           CASE WHEN units_first > 0 THEN spend_first / units_first END AS price_first,
           CASE WHEN units_last  > 0 THEN spend_last  / units_last  END AS price_last
    FROM ends e
)
SELECT c.brand_name, c.generic_name, c.drug_class, c.is_glp1,
       p.first_year, p.last_year,
       ROUND(c.spend_first, 0) AS spend_first,
       ROUND(c.spend_last, 0)  AS spend_last,
       ROUND(c.spend_change, 0) AS spend_change,
       CASE WHEN c.spend_first > 0
            THEN ROUND(POWER(c.spend_last / c.spend_first, 1.0 / (p.last_year - p.first_year)) - 1, 4)
       END AS spend_cagr,
       ROUND(c.claims_first, 0) AS claims_first,
       ROUND(c.claims_last, 0)  AS claims_last,
       ROUND(c.benes_first, 0)  AS benes_first,
       ROUND(c.benes_last, 0)   AS benes_last,
       ROUND(c.price_first, 4)  AS price_per_unit_first,
       ROUND(c.price_last, 4)   AS price_per_unit_last,
       CASE WHEN c.price_first > 0 THEN ROUND(c.price_last / c.price_first - 1, 4) END AS price_per_unit_change,
       CASE WHEN c.price_first IS NOT NULL AND c.units_last IS NOT NULL
            THEN ROUND((c.units_last - c.units_first) * c.price_first, 0) END AS volume_effect,
       CASE WHEN c.price_first IS NOT NULL AND c.price_last IS NOT NULL
            THEN ROUND((c.price_last - c.price_first) * c.units_last, 0) END AS price_effect,
       CASE
           WHEN c.spend_first IS NULL OR c.spend_first = 0 THEN 'New since ' || p.first_year
           WHEN c.spend_last IS NULL OR c.spend_last = 0   THEN 'Left Part D'
           WHEN c.spend_change <= 0                        THEN 'Spending fell'
           WHEN (c.price_last - c.price_first) * c.units_last >= p.driver_threshold * c.spend_change
                THEN 'Price-driven'
           WHEN (c.units_last - c.units_first) * c.price_first >= p.driver_threshold * c.spend_change
                THEN 'Volume-driven'
           ELSE 'Mixed'
       END AS growth_driver
FROM calc c CROSS JOIN v_params p;

-- 4. Spending by drug class and year.
DROP VIEW IF EXISTS v_class_year;
CREATE VIEW v_class_year AS
SELECT drug_class, year,
       COUNT(*)                         AS drugs,
       ROUND(SUM(total_spending), 0)    AS total_spending,
       ROUND(SUM(total_claims), 0)      AS total_claims,
       ROUND(SUM(share_of_part_d), 4)   AS share_of_part_d
FROM v_drug_year
GROUP BY drug_class, year;

-- 5. Class growth from first to last year, with each class's share of all Part D growth.
DROP VIEW IF EXISTS v_class_growth;
CREATE VIEW v_class_growth AS
WITH g AS (
    SELECT drug_class,
           SUM(COALESCE(spend_first, 0)) AS spend_first,
           SUM(COALESCE(spend_last, 0))  AS spend_last,
           SUM(spend_change)             AS spend_change,
           SUM(COALESCE(volume_effect, 0)) AS volume_effect,
           SUM(COALESCE(price_effect, 0))  AS price_effect,
           SUM(CASE WHEN growth_driver LIKE 'New since%' THEN spend_last ELSE 0 END) AS new_drug_spend
    FROM v_drug_growth GROUP BY drug_class
),
tot AS (SELECT SUM(spend_change) AS all_change FROM v_drug_growth)
SELECT g.drug_class,
       ROUND(g.spend_first, 0) AS spend_first,
       ROUND(g.spend_last, 0)  AS spend_last,
       ROUND(g.spend_change, 0) AS spend_change,
       CASE WHEN g.spend_first > 0 THEN ROUND(g.spend_last / g.spend_first - 1, 4) END AS pct_change,
       ROUND(g.spend_change / tot.all_change, 4) AS share_of_all_growth,
       ROUND(g.volume_effect, 0) AS volume_effect,
       ROUND(g.price_effect, 0)  AS price_effect,
       ROUND(g.new_drug_spend, 0) AS spend_on_new_drugs
FROM g CROSS JOIN tot;

-- 6. GLP-1 / GIP-GLP-1 drugs by year: spending, claims, beneficiaries, cost per claim,
--    and their share of all Part D spending.
DROP VIEW IF EXISTS v_glp1_year;
CREATE VIEW v_glp1_year AS
SELECT brand_name, generic_name, year,
       ROUND(total_spending, 0)       AS total_spending,
       ROUND(total_claims, 0)         AS total_claims,
       ROUND(total_beneficiaries, 0)  AS total_beneficiaries,
       ROUND(avg_spend_per_claim, 2)  AS avg_spend_per_claim,
       ROUND(avg_spend_per_unit, 2)   AS avg_spend_per_unit,
       share_of_part_d
FROM v_drug_year
WHERE is_glp1 = 1;

-- 7. Spending by manufacturer and year (manufacturer rows, not 'Overall'), with the
--    manufacturer's GLP-1 spending and how much of its Part D business that is.
DROP VIEW IF EXISTS v_manufacturer_year;
CREATE VIEW v_manufacturer_year AS
SELECT s.manufacturer, s.year,
       COUNT(DISTINCT s.brand_name || '|' || s.generic_name) AS products,
       ROUND(SUM(s.total_spending), 0) AS total_spending,
       ROUND(SUM(CASE WHEN c.is_glp1 = 1 THEN s.total_spending ELSE 0 END), 0) AS glp1_spending,
       ROUND(SUM(CASE WHEN c.is_glp1 = 1 THEN s.total_spending ELSE 0 END) / SUM(s.total_spending), 4) AS glp1_share
FROM drug_spending s
JOIN v_drug_class c USING (brand_name, generic_name)
WHERE s.manufacturer <> 'Overall'
GROUP BY s.manufacturer, s.year;

-- 8. Drugs selected for Medicare price negotiation, with their latest-year gross spending.
DROP VIEW IF EXISTS v_negotiated;
CREATE VIEW v_negotiated AS
SELECT d.brand_name, d.generic_name, d.drug_class, n.selected_drug, n.price_effective_year,
       d.year, ROUND(d.total_spending, 0) AS total_spending, d.share_of_part_d
FROM v_drug_year d
JOIN negotiated_drugs n ON LOWER(d.brand_name) LIKE n.brand_pattern
WHERE d.year = (SELECT last_year FROM v_params);

-- 9. Concentration: what share of each year's spending the top N drugs account for.
DROP VIEW IF EXISTS v_concentration;
CREATE VIEW v_concentration AS
WITH ranked AS (
    SELECT year, total_spending,
           ROW_NUMBER() OVER (PARTITION BY year ORDER BY total_spending DESC) AS rnk
    FROM v_drug_year
)
SELECT r.year,
       COUNT(*) AS drugs,
       ROUND(SUM(CASE WHEN r.rnk <= 10  THEN r.total_spending END) / SUM(r.total_spending), 4) AS top10_share,
       ROUND(SUM(CASE WHEN r.rnk <= 50  THEN r.total_spending END) / SUM(r.total_spending), 4) AS top50_share,
       ROUND(SUM(CASE WHEN r.rnk <= 100 THEN r.total_spending END) / SUM(r.total_spending), 4) AS top100_share,
       ROUND(SUM(r.total_spending), 0) AS total_spending
FROM ranked r
GROUP BY r.year;

-- 10. Total Part D spending, claims and spending per claim by year.
DROP VIEW IF EXISTS v_part_d_year;
CREATE VIEW v_part_d_year AS
SELECT year,
       ROUND(SUM(total_spending), 0) AS total_spending,
       ROUND(SUM(total_claims), 0)   AS total_claims,
       ROUND(SUM(total_spending) / SUM(total_claims), 2) AS spending_per_claim,
       ROUND(SUM(CASE WHEN is_glp1 = 1 THEN total_spending ELSE 0 END), 0) AS glp1_spending,
       ROUND(SUM(CASE WHEN is_glp1 = 1 THEN total_spending ELSE 0 END) / SUM(total_spending), 4) AS glp1_share
FROM v_drug_year
GROUP BY year;
