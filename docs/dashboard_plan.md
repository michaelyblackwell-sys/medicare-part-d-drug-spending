# Power BI dashboard plan

Tables (all in `data/clean/`): `part_d_year.csv`, `drug_year.csv` (main), `drug_growth.csv`, `class_year.csv`, `class_growth.csv`, `glp1_year.csv`, `manufacturer_year.csv`, `negotiated_drugs_latest_year.csv`.

## Build steps

1. Open Power BI Desktop. Home > Get data > Text/CSV. Load each file above. In the preview, check that money columns are Decimal Number and `year` is Whole Number, then Load.
2. Model view: create a relationship from `drug_growth` to `drug_year` on two columns by adding a key first. In Power Query (Transform data), add a custom column `drug_key = [brand_name] & "|" & [generic_name]` to `drug_year`, `drug_growth`, `glp1_year` and `negotiated_drugs_latest_year`. Close & Apply, then drag `drug_growth[drug_key]` onto `drug_year[drug_key]` (one to many).
3. Create a `Year` table: Modeling > New table > `Year = DISTINCT(part_d_year[year])`. Relate it to `year` in `part_d_year`, `drug_year`, `class_year`, `glp1_year` and `manufacturer_year` (one to many).
4. Create the measures below (Modeling > New measure), one at a time.
   ```
   Total spending = SUM(drug_year[total_spending])
   GLP-1 spending = CALCULATE([Total spending], drug_year[is_glp1] = 1)
   GLP-1 share = DIVIDE([GLP-1 spending], [Total spending])
   Spending per claim = DIVIDE([Total spending], SUM(drug_year[total_claims]))
   Growth added = SUM(drug_growth[spend_change])
   Price effect = SUM(drug_growth[price_effect])
   Volume effect = SUM(drug_growth[volume_effect])
   ```
5. Format: money in billions with one decimal (Format > Display units > Billions), shares as percentages with one decimal.
6. Build the pages below. Add a Year slicer to pages 1, 2 and 4 and sync it (View > Sync slicers).

## Page 1: Overview
- Title: "What's driving Medicare Part D drug spending?"
- KPI cards: latest-year total spending, growth since the first year, GLP-1 share of spending.
- Line chart: `Year` on the axis, `Total spending` and `GLP-1 spending` as values.
- Text box: "All figures are gross spending before manufacturer rebates."

## Page 2: Where the money goes
- Bar chart: top 25 drugs by `Total spending` (Filters pane > Top N = 25 by Total spending), colored by `drug_class`.
- Treemap: `drug_class` by `Total spending`.
- Card: top 10 drugs' share of spending (from `v_concentration` in results, or a measure).

## Page 3: What's driving growth
- Waterfall chart: `drug_class` as Category, `Growth added` as Y-axis, sorted largest first.
- Stacked bar: each class's `Volume effect` and `Price effect` side by side, so price-driven and volume-driven classes stand out.
- Table: top 25 drugs by `spend_change` with `growth_driver`, conditional formatting on `growth_driver` (one color for Price-driven, one for Volume-driven).

## Page 4: GLP-1s
- Line chart: `glp1_year` spending by `brand_name` over `year`.
- Clustered column: claims by brand and year.
- Line chart: `avg_spend_per_claim` by brand and year, to show whether cost per fill is rising or flat.
- Card: GLP-1 share of Part D in the latest year.

## Page 5: Manufacturers
- Bar chart: top 15 manufacturers by `total_spending` in the latest year (filter `year` to the last year).
- Line chart: Eli Lilly vs. Novo Nordisk GLP-1 spending by year (filter `manufacturer` with "contains" Lilly or Novo).

## Page 6: Recommendations
- Add a donut chart from `negotiated_drugs_latest_year`: `price_effective_year` as Legend, `total_spending` as Values, plus a card for the remaining 64% (latest-year total minus the negotiated drugs).
- One text box per recommendation from the README, each with the number it rests on (66% of increases volume-driven; about half (50%) of growth from three classes; $6.5 billion GLP-1 what-if; 36% in negotiated drugs; top 10 = 28.5%).
- Next to each, the visual that supports it, copied from an earlier page (Ctrl+C, Ctrl+V keeps it synced to the same fields).
- Bottom: "Limits" text box (gross before rebates; no strength or dosage form; Part D only, not Part B or commercial plans).

## Page 7: About
- Sources, method and limits (copy from the README) and a link to the GitHub repo (https://github.com/michaelyblackwell-sys/medicare-part-d-drug-spending).

## Design
- One accent color for GLP-1s used on every page; neutral grays for other drugs.
- Same two colors for Price-driven and Volume-driven everywhere.
- Publish to the web from Power BI Service only once the checklist in `docs/sources.md` is done.
