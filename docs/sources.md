# Sources

## Main data: CMS Medicare Part D Spending by Drug

- Publisher: Centers for Medicare & Medicaid Services (CMS)
- Dataset (data.gov catalog entry, which links to the CMS download): https://catalog.data.gov/dataset/medicare-part-d-spending-by-drug
- Latest release found: RY26 (methodology dated June 3, 2026), covering calendar years 2020 to 2024.
- Methodology: https://data.cms.gov/sites/default/files/2026-06/d7e0a571-9d08-40ec-8278-1b2300f59424/DSD_PTD_RY26_20260603_Methodology_WDDSE_508.pdf
- Data dictionary (2025 release, same column layout expected): https://data.cms.gov/sites/default/files/2025-05/Medicare%20Part%20D%20Spending%20by%20Drug%20Data%20Dictionary%2020250425_508.pdf

### Download record

| Field | Value |
|---|---|
| File name | DSD_PTD_RY26_P04_V10_DY24_BGM.csv |
| Download URL | https://data.cms.gov/sites/default/files/2026-06/98218f98-166c-4723-8438-c344a4ef96a6/DSD_PTD_RY26_P04_V10_DY24_BGM.csv |
| Listed in | https://data.cms.gov/data.json, dataset "Medicare Part D Spending by Drug", modified 2026-06-25 |
| Downloaded on | December 23, 2026 (06:16 UTC) |
| Size | 5,326,806 bytes |
| Rows | 14,536 (plus header) |
| Years | 2020 to 2024 |
| SHA-256 | 5dcc9d7bd7d7f88d9f6b24485c06d961ed6d70f9aa6deffa50dd47a6854c2a55 |

The file goes in `data/raw/cms/`. It is left out of git (see `.gitignore`) because of its size; anyone can rebuild by downloading the same release and running `scripts/build.py`. The SHA-256 lets a reader confirm they have the same file.

## Drug classes (`data/raw/drug_classes.csv`)

The CMS file has no therapeutic class. Classes here are my own grouping of well-known ingredients, matched on the generic name. Only the listed ingredients get a class; every other drug is "Other". Edit the CSV to add classes.

## Drugs selected for Medicare price negotiation (`data/raw/negotiated_drugs.csv`)

- Source: CMS, Selected Drugs and Negotiated Prices: https://www.cms.gov/priorities/medicare-prescription-drug-affordability/overview/medicare-drug-price-negotiation-program/selected-drugs-and-negotiated-prices (read December 23, 2026)
- 10 drugs with negotiated prices from January 1, 2026 and 15 from January 1, 2027, all Part D.
- The same page lists some drugs as coming off the list later (Entresto, NovoLog/Fiasp, Stelara, Xarelto on January 1, 2027; Farxiga, Januvia, Janumet, Ofev, Pomalyst on January 1, 2028). The analysis counts all 25 as selected; check the page again before publishing.
- Matching is by brand name, so unbranded versions (for example insulin aspart sold without the NovoLog name) aren't counted.

## CMS caveats to keep in mind

- Spending is gross drug cost (what plans and enrollees paid at the pharmacy), before manufacturer rebates and discounts. Net spending is lower, and rebates vary a lot by drug, so a high gross figure doesn't always mean a high net cost.
- Beneficiary counts under 11 are suppressed.
- The file has no strength or dosage form, so "price per dosage unit" mixes forms for some drugs.
- CMS flags unusual per-unit values with Outlier_Flag; the same-ingredient comparison leaves flagged rows out.
- Part D excludes drugs used only for weight loss, so most GLP-1 spending here is for diabetes; Wegovy became coverable in 2024 for heart risk reduction.

## Checks done (December 23, 2026)
- [x] Official CSV downloaded and recorded above.
- [x] Build ran with 0 "Overall" rows that differ from the sum of their manufacturers.
- [x] Yearly totals, claims, GLP-1 totals and Eliquis, Ozempic and Mounjaro 2024 spending recomputed straight from the CSV without SQL; all matched the SQL results.
- [x] Findings and recommendations in README.md written from `results/query_results.txt`.

## Before publishing
- [ ] Open the CMS negotiation page again and confirm `data/raw/negotiated_drugs.csv` still matches.
