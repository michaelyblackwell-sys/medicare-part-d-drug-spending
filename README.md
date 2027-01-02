# What's driving Medicare Part D drug spending?

Gross Medicare Part D spending rose 49% from 2020 to 2024, and I wanted to know why. At the default 60% classification threshold, volume-led drugs account for the largest share of gross increases, with GLP-1 drugs (Ozempic, Mounjaro and the like) the largest class-level contributor to net growth. I end with what I think a health plan or a drug maker could do about it.

**Tools:** SQL (SQLite), Python for loading, and an interactive web page.

**Live page:** https://michaelyblackwell.com/medicare-part-d.html

**Code and data:** https://github.com/michaelyblackwell-sys/medicare-part-d-drug-spending

## The questions, and the decision each one supports

| Question | Decision it informs |
|---|---|
| How big is Part D spending and how fast is it growing? (Q1) | How much budget pressure to plan for |
| Which drugs cost the most, and how concentrated is spending? (Q2, Q12) | Which drugs belong on a cost-management watch list |
| Which classes drove growth, and was it price or volume? (Q3 to Q5) | Which classes to prioritize, and which lever fits: price (negotiation, rebates) or volume (prior authorization, step therapy) |
| How fast are GLP-1s growing in spending, claims and cost per claim? (Q6 to Q8) | Whether GLP-1 growth is a budget risk, and how big |
| How do manufacturers compare, including Eli Lilly and Novo Nordisk? (Q9, Q10) | Where a drug maker's revenue is concentrated |
| How much spending is in drugs with Medicare negotiated prices? (Q11) | How much of the budget will reprice on its own, and where cost-management effort is better spent |

## Key findings (2020 to 2024, gross spending)

- **Part D spending rose 49%, from $194.1 billion to $288.7 billion.** Claims rose only 18%, so each claim cost about 26% more ($133 to $169).
- **Volume-led drugs accounted for 66% of gross increases.** At the default 60% classification threshold, their entire increases account for 66% of $140.1 billion in gross positive changes, against 4% for price-led drugs and 22% for drugs new to the data. This classification is not a decomposition of the $94.6 billion net change.
- **GLP-1s are the biggest single driver.** Their spending grew from $7.2 billion to $27.9 billion, 22% of the net growth. Claims rose 3.7 times while spending per claim barely moved.
- **Three classes made up about half the growth.** GLP-1s, SGLT2 inhibitors (such as Jardiance and Farxiga) and immunology drugs together added $47.6 billion. Oral cancer drugs and oral anticoagulants came next, and the anticoagulant Eliquis is the top drug overall at $20.8 billion.
- **Insulin spending halved in 2024.** It fell from $15.9 billion to $7.7 billion while claims stayed flat, so this was a drop in price. Without it, Part D would have grown about 7.7% that year instead of 4.7%.
- **Spending is getting more concentrated.** The top 10 drugs went from 20.3% of spending to 28.5%.
- **36% of 2024 spending is in drugs with Medicare negotiated prices.** Ten of them have prices starting in 2026 and fifteen in 2027. Four leave the program on January 1, 2027, which brings the share down to about 31%.
- **GLP-1s dominate the two leading diabetes drug makers.** They were 84% of Novo Nordisk's 2024 Part D spending and 71% of Eli Lilly's. Within Lilly, Mounjaro is growing quickly while Trulicity shrinks ($7.4 billion to $5.5 billion in 2024).

The fuller numbers behind each one are in [results/query_results.txt](results/query_results.txt).

## Recommendations

I wrote these for a Part D plan unless I say otherwise. One caution before you read them: the figures don't subtract rebates, which CMS doesn't publish for each drug (see Limits).

1. **Manage how drugs are used as well as what they cost.** Volume-driven drugs added 66% of all increases and price-driven drugs 4%. Review utilization and prescribing patterns alongside prices and rebates. The classification does not establish the savings or effects of any particular intervention.
2. **Start with three classes.** GLP-1s, SGLT2 inhibitors and immunology drugs added 50% of net growth ($47.6 billion). A review of these three covers about half the problem.
3. **Budget for GLP-1s as their own line item.** If 2024's 23% GLP-1 growth repeats, it adds about $6.5 billion in a year and takes GLP-1s to 11.7% of Part D. I would track claims, since they (rather than the price of each one) drive this class.
4. **Re-baseline forecasts for negotiated prices.** 36% of 2024 spending is in drugs whose Medicare price is set by negotiation from 2026 or 2027, falling to about 31% on January 1, 2027, when four drugs leave the program. Forecasts that grow these drugs at past rates will overstate cost, and plan-level contracting effort is better spent on the rest.
5. **Keep a 10-drug watch list.** The top 10 drugs are 28.5% of spending and rising, so a short list covers more than a quarter of the budget.
6. **For a drug maker (for example Lilly):** GLP-1s are 71% of Lilly's Part D spending and the semaglutide drugs get a negotiated Medicare price in 2027. Plan for how plans may change formulary placement between semaglutide and tirzepatide, and watch the shift already under way from Trulicity to Mounjaro.

## Data

- **CMS Medicare Part D Spending by Drug**, latest release (RY26, calendar years 2020 to 2024), downloaded from data.cms.gov on December 23, 2026. One row per brand name, generic name and manufacturer, plus an "Overall" row per drug.
- **Drugs selected for Medicare price negotiation:** CMS's Selected Drugs and Negotiated Prices page.
- **Drug classes:** my own grouping of well-known ingredients (GLP-1s, SGLT2 inhibitors, anticoagulants and others), in `data/raw/drug_classes.csv`. Everything else is "Other".

Exact file, download date and checksum are in [docs/sources.md](docs/sources.md).

## Method

1. `scripts/build.py` reshapes the CMS file from one column per year into one row per drug, manufacturer and year, and loads it into SQLite.
2. Drug-level figures use the "Overall" rows; manufacturer figures use the manufacturer rows. The build checks that each "Overall" row equals the sum of its manufacturers.
3. **Price vs. volume:** each drug's change in spending from the first to the last year is split into a volume effect (more dosage units at the old price) and a price effect (the change in price per unit on today's volume). The two add up to the total change. A drug is "Price-driven" or "Volume-driven" when that part explains at least 60% of its growth (editable in `data/raw/assumptions.csv`), "New" when it had no Part D spending in the first year.
4. **GLP-1 scenario:** one year ahead at the latest yearly GLP-1 growth rate, with all other spending held flat. A what-if, not a forecast.
5. **Negotiated drugs:** brand names matched to the drugs CMS selected for price negotiation (`data/raw/negotiated_drugs.csv`), using each drug's 2024 spending.
6. **Check:** yearly totals, GLP-1 totals and the top drugs were recomputed straight from the CMS file, without SQL, and matched.

## Repository layout

```
data/raw/cms/          official CMS file (not in git; see docs/sources.md)
data/raw/drug_classes.csv, negotiated_drugs.csv, assumptions.csv
data/clean/            cleaned tables with the results
sql/01_schema.sql      tables
sql/02_views.sql       analysis views (classes, growth split, GLP-1s, manufacturers, negotiated drugs)
sql/03_questions.sql   the questions above, one query each
scripts/build.py       reshapes and loads the CMS file, runs the SQL, exports data/clean/
results/query_results.txt   output of every query
docs/sources.md             source links, download record and caveats
```

To rebuild: put the CMS CSV in `data/raw/cms/`, then run `python3 scripts/build.py > results/query_results.txt` (Python 3 standard library only).

## Limits

- **Gross spending before rebates.** CMS doesn't publish rebates per drug. Brands with large rebates, including many diabetes drugs, cost Medicare less than these figures show, so price-driven growth may be partly offset.
- No strength or dosage form, and "dosage unit" can change with packaging. Ozempic's spending per unit fell 20% while its spending per claim rose 3%, so per-unit price splits are rough for some drugs. The GLP-1 findings use claims and spending per claim for that reason. Comparing brands with cheaper versions of the same ingredient was dropped for the same reason.
- Part D only (drugs from pharmacies). Drugs given in a doctor's office are in Part B and not covered here.
- Data ends in 2024, so it doesn't show the effect of negotiated prices that start in 2026 and 2027. CMS also lists some selected drugs (Entresto, NovoLog/Fiasp, Stelara and Xarelto on January 1, 2027; Farxiga, Januvia, Janumet, Ofev and Pomalyst on January 1, 2028) as coming off the list, so the 36% falls to about 31% in 2027 and shrinks again in 2028.
- The 2024 GLP-1 growth rate is used for a one-year what-if, not a forecast.
- Drug classes cover selected ingredients only.
