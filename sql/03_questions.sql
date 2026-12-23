-- The questions the project answers, each tied to a decision a health plan, plan sponsor or
-- drug maker could make. Each query runs on the views in 02_views.sql.
-- All spending is gross (before manufacturer rebates).

-- Q1. How big is Part D drug spending, how fast is it growing, and how much is GLP-1s?
--     Decision: how much budget pressure to plan for.
SELECT year, total_spending, total_claims, spending_per_claim, glp1_spending, glp1_share
FROM v_part_d_year
ORDER BY year;

-- Q2. Which drugs cost the most in the latest year?
--     Decision: which drugs belong on a cost-management watch list.
SELECT d.brand_name, d.generic_name, d.drug_class, d.total_spending, d.share_of_part_d,
       d.total_claims, d.total_beneficiaries, d.avg_spend_per_bene
FROM v_drug_year d CROSS JOIN v_params p
WHERE d.year = p.last_year
ORDER BY d.total_spending DESC
LIMIT (SELECT top_n FROM v_params);

-- Q3. Which drug classes drove the growth, and was it more price or more volume?
--     Decision: which classes to prioritize, and which lever fits (price for negotiation and
--     rebates, volume for utilization management such as prior authorization).
SELECT drug_class, spend_first, spend_last, spend_change, pct_change, share_of_all_growth,
       volume_effect, price_effect, spend_on_new_drugs
FROM v_class_growth
ORDER BY spend_change DESC;

-- Q4. Which drugs added the most spending, and what drove each one?
SELECT brand_name, generic_name, drug_class, spend_first, spend_last, spend_change, spend_cagr,
       price_per_unit_change, volume_effect, price_effect, growth_driver
FROM v_drug_growth
WHERE spend_last >= (SELECT min_spend FROM v_params)
ORDER BY spend_change DESC
LIMIT (SELECT top_n FROM v_params);

-- Q5. How much of all growth came from price, from volume, and from newly launched drugs?
--     share_of_increases: share of the total added by drugs whose spending went up.
SELECT growth_driver,
       COUNT(*)                   AS drugs,
       ROUND(SUM(spend_change), 0) AS spend_change,
       CASE WHEN SUM(spend_change) > 0 THEN
           ROUND(SUM(spend_change) / (SELECT SUM(spend_change) FROM v_drug_growth WHERE spend_change > 0), 4)
       END AS share_of_increases
FROM v_drug_growth
GROUP BY growth_driver
ORDER BY spend_change DESC;

-- Q6. GLP-1 and GIP/GLP-1 drugs by year.
SELECT brand_name, generic_name, year, total_spending, total_claims, total_beneficiaries,
       avg_spend_per_claim, share_of_part_d
FROM v_glp1_year
ORDER BY brand_name, generic_name, year;

-- Q7. GLP-1 growth compared with everything else: spending, claims and cost per claim.
--     Decision: whether GLP-1 growth is a budget risk (fast volume growth at a high cost per claim).
SELECT CASE WHEN is_glp1 = 1 THEN 'GLP-1 / GIP-GLP-1' ELSE 'All other drugs' END AS grp,
       year,
       ROUND(SUM(total_spending), 0) AS total_spending,
       ROUND(SUM(total_claims), 0)   AS total_claims,
       ROUND(SUM(total_spending) / SUM(total_claims), 2) AS spending_per_claim
FROM v_drug_year
GROUP BY grp, year
ORDER BY grp, year;

-- Q8. One-year scenario: if GLP-1 spending grows next year at its latest yearly rate and
--     everything else stays flat, what share of Part D would GLP-1s reach?
--     A simple what-if, not a forecast.
WITH y AS (
    SELECT year, total_spending, glp1_spending FROM v_part_d_year
),
last2 AS (
    SELECT
        MAX(CASE WHEN year = (SELECT last_year FROM v_params)     THEN glp1_spending END) AS glp1_last,
        MAX(CASE WHEN year = (SELECT last_year FROM v_params) - 1 THEN glp1_spending END) AS glp1_prev,
        MAX(CASE WHEN year = (SELECT last_year FROM v_params)     THEN total_spending END) AS total_last
    FROM y
)
SELECT ROUND(glp1_last / glp1_prev - 1, 4)                         AS latest_glp1_growth,
       ROUND(glp1_last * glp1_last / glp1_prev, 0)                 AS glp1_next_year_scenario,
       ROUND(glp1_last * glp1_last / glp1_prev - glp1_last, 0)     AS added_spending_scenario,
       ROUND(glp1_last / total_last, 4)                            AS glp1_share_now,
       ROUND((glp1_last * glp1_last / glp1_prev)
             / (total_last - glp1_last + glp1_last * glp1_last / glp1_prev), 4) AS glp1_share_scenario
FROM last2;

-- Q9. Manufacturers with the most Part D spending in the latest year, and how much of it is GLP-1s.
SELECT m.manufacturer, m.products, m.total_spending, m.glp1_spending, m.glp1_share
FROM v_manufacturer_year m CROSS JOIN v_params p
WHERE m.year = p.last_year
ORDER BY m.total_spending DESC
LIMIT (SELECT top_n FROM v_params);

-- Q10. The two GLP-1 makers over time: Eli Lilly vs. Novo Nordisk.
SELECT CASE WHEN LOWER(manufacturer) LIKE '%lilly%' THEN 'Eli Lilly'
            WHEN LOWER(manufacturer) LIKE '%novo%'  THEN 'Novo Nordisk' END AS maker,
       year,
       ROUND(SUM(glp1_spending), 0)  AS glp1_spending,
       ROUND(SUM(total_spending), 0) AS total_spending
FROM v_manufacturer_year
WHERE LOWER(manufacturer) LIKE '%lilly%' OR LOWER(manufacturer) LIKE '%novo%'
GROUP BY maker, year
ORDER BY maker, year;

-- Q11. How much of the latest year's spending is in drugs with Medicare negotiated prices
--      starting in 2026 or 2027? Decision: how much of the drug budget will reprice on its own,
--      and where a plan's own cost-management effort is better spent elsewhere.
SELECT price_effective_year,
       COUNT(DISTINCT selected_drug)  AS selected_drugs,
       ROUND(SUM(total_spending), 0)  AS total_spending,
       ROUND(SUM(share_of_part_d), 4) AS share_of_part_d
FROM v_negotiated
GROUP BY price_effective_year
ORDER BY price_effective_year;

-- Q12. How concentrated is spending? Share of each year's total in the top 10, 50 and 100 drugs.
SELECT year, drugs, top10_share, top50_share, top100_share
FROM v_concentration
ORDER BY year;
