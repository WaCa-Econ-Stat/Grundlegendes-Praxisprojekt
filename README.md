# Extreme poverty below $3/day – project structure and conventions

Group project (descriptive statistics, BSc Statistics, LMU, WiSe 2026/27). Task: see `project_summary.pdf`
(questions 1–2 are essential, 3–5 optional). Graded deliverable: a 15-minute oral presentation;
the repository is for us, not graded.

**For humans and AI assistants:** this file explains *why* the code is structured as it is.
The structure is deliberately small. Please keep it unless there is a concrete reason to change it,
and update this README when you change it.

## Quick start
```r
renv::restore()        # once
source("run_all.R")    # raw data -> cleaned data, figures and their CSV inputs
```
Working directory = project root (open the RStudio project). All paths are relative to it.
The same run is available from the terminal with `Rscript run_all.R`.
Tested with R 4.5 (`renv.lock` was created with R 4.5.1); with a different R version `renv::restore()` may
need to compile packages from source.


## Figures and their data

`output/figures/` contains PNG and PDF versions. For each figure, `output/figure_data/` contains a CSV
with the same basename and the values used to draw it. The plots use ggplot2's standard grey theme.

| Figure | Data behind it |
| --- | --- |
| `01_regionale_verlaeufe` | Published 3-dollar estimates for the seven World Bank regions, 1990–2024. |
| `02_laendervergleich` | Up to five largest falls and rises in percentage points, using the same actual reporting years for every country. |
| `03_regionaler_gegenlauf` | National and regional endpoints for up to three opposite-direction cases within the common period, one per region. Cases are ranked by the smaller of the two absolute changes. The complete series is in the checks. |
| `04_laenderauswahl_sensitivitaet` | Country counts and median interval lengths by the number of surveys in each country's longest comparable series. A `.tex` fragment accompanies the PDF and PNG. |
| `04b_laender_je_auswahlregel` | One annual percentage-point change per country from its longest comparable series, grouped by the number of surveys, with a median for each group. |
| `05_absolut_und_relativ` | The three largest increases in percentage points and the three largest relative increases in the common period, shown in both units with their initial quotes. |
| `06_insgesamt_und_pro_jahr` | Two country dot plots for the same countries' longest comparable series, showing total and annual change in percentage points. |
| `06b_relativ_insgesamt_und_pro_jahr` | Same countries and ordering as figure 6, showing total and annual relative percent changes. Each panel has its own x scale. |
| `07a_regionale_erhebungsarten` | 100% stacked shares in all seven regions by the method in each country's latest national reporting year in 2015–2024. Every country in the course data counts once. |
| `07_erhebungsarten` | Number of countries in each region with at least one income–consumption pair in the same reporting year, using the same pairs as figure 8. |
| `08_einkommen_und_konsum` | All same-country, same-reporting-year income–consumption pairs as transparent points, with the median per country in black. Jitter is vertical only, so the plotted differences on the x-axis remain exact. |
| `09_alternative_armutsgrenzen` | The same published world series for each of the 3-, 4.20- and 8.30-dollar lines. |

## Country selection

All national comparisons use the 1990–2024 course data. A series is bounded by the welfare measure
and a continuous spell with a known PIP comparability code. A break or missing code splits the spell.
The common period uses exact reporting years. Among every eligible pair of years, it maximizes the
number of World Bank regions represented, then the number of eligible countries, then the duration.
An earlier start breaks any remaining tie. If a country has more than one eligible measure within
that common period, the series with more surveys wins, followed by OWID endpoint coverage, then
the welfare measure in alphabetical order.

The full-period comparison selects the longest comparable spell available to each country within
1990–2024. The actual endpoints are the first and last eligible surveys in that spell. Exact survey
counts and cumulative thresholds are exported. The plots group rows into 2, 3, 4, 5, 6–9, 10–19 and 20+ surveys.
Groups can cover different countries and intervals. Annual change in percentage points is the endpoint
change divided by elapsed years. Total relative change is `100 * (end / start - 1)` and the compound
annual relative change is `100 * ((end / start)^(1 / years_elapsed) - 1)`. Both relative measures are
undefined when the initial quote is zero. A zero final quote yields −100% under both relative measures, regardless of the interval length. National 3-dollar quotes use `100 * headcount`.

`output/checks/` contains input checksums, R session information and the following audit data:

- `country_common_period_candidates.csv` records coverage and duration for every candidate period.
- `country_comparable_survey_rows.csv` records the underlying surveys and their spell IDs.
- `country_selection.csv` records eligible intervals and flags the common and longest selections.
- `country_scenario_membership.csv` records the longest included series per country and whether it also appears in the common period.
- `country_survey_counts.csv` lists exact and cumulative counts of series by survey frequency.
- `country_change_metrics.csv` gives all four measures and the actual endpoints for each country in each comparison.
- `country_change_rankings.csv` ranks those same rows separately by each of the four measures.
- `survey_method_pairs.csv` gives the survey values and metadata for each income–consumption pair.
  `survey_pair_coverage_countries.csv` records which countries could form a pair, and
  `survey_method_metadata_sensitivity.csv` gives results with and without restricting the metadata
  for the overlapping countries.

## Layout
```
data/                raw data (never modified)
R/00_setup.R         packages, German labels, PDF/PNG and CSV export
R/01_data_prep.R     raw data -> data_clean/surveys.rds, aggregates.rds, china.rds
R/02_country_comparison.R  eligibility and selection of country survey series
R/fig_<n>_<topic>.R  plain ggplot code, organised by analysis block
explore/<name>_*.R   personal, interactive exploration; not run by run_all.R
run_all.R            runs 01_data_prep.R and all R/fig_*.R
data_clean/          generated (.rds)
output/figures/      generated: <name>.pdf and <name>.png
output/figure_data/  generated: <name>.csv with plotted values
output/checks/       generated: checks and selection tables
report/              later: LaTeX beamer or Quarto slides (format not decided yet)
```

## Design decisions
1. **Plots are ggplot objects in plain scripts, not functions.** This lets us run them line by line,
   inspect and tweak them. Do not wrap figures into a "make_figure()" layer.
2. **Standard ggplot2 style.** Analysis figures use the default grey theme and default palettes.
3. **German labels in the plots.** Source keys and data levels are retained in the exported tables.
4. **Figures and their inputs are written together.** Each figure has a same-name CSV.
   PDF uses the base R device with WinAnsi encoding.
5. **Data prep produces base data only.** No plot-specific tables in `01_data_prep.R`. Subsets and
   derived tables live in the figure or exploration scripts, so dropping a plot leaves no dead code
   in the data layer.
6. **One table per observational unit (tidy data), not one big table.** Country surveys (irregular years,
   two welfare types possible per country-year, PIP variables) and modelled aggregates (annual, incl.
   projections, no PIP variables) are different units. A single merged table had 34 of 51 columns empty
   for aggregates and needed two filter variables in every analysis; forgetting one silently mixed
   aggregates into country statistics. Shared columns keep identical names in both tables, so
   country-vs-region work stays one join (`on = .(region_name, year)`) and one-layer plots one
   `rbind(..., fill = TRUE)`.
7. **One version per plot, German plot text.** There are no parallel "original/paper" variants.
8. **History:** an earlier pipeline (`code/`: two versions per plot, base-R map with hand-coded
   projection, figure-export manifest) was removed on purpose. Do not restore it.

## Data (`data_clean/*.rds`, data.tables)
Units everywhere: `pct_below_*` and `child_mortality` in % (per 100); PIP measures are **proportions 0–1**.

**`surveys.rds`**: one row per country × survey year × welfare type (2475 rows); unique key
`country_code, year, welfare_type`. Country values exist only for survey years (1963–2025).

| column | meaning |
|---|---|
| `country_name`, `country_code`, `region_name`, `region_code` | OWID name (else PIP), ISO3, World Bank region (PIP spelling) |
| `welfare_type` | `income` or `consumption`; 88 country-years have both |
| `owid_selected` | TRUE = the one survey OWID uses per country-year (2280 rows); FALSE = further PIP surveys |
| `pct_below_1` … `pct_below_40` | % below the line (int. $/day, 2021 PPP), from OWID, only for `owid_selected` rows; exception: `pct_below_3` is filled for all rows (`100 * headcount`) |
| `child_mortality` | deaths before age 5 per 100 live births (UN IGME via OWID), up to 2024 |
| PIP columns | `headcount`, `poverty_gap`, `gini`, `mld`, `mean`, `median`, deciles, `reporting_pop`, `reporting_gdp`, `survey_comparability`, …; see `data/worldbank_pip_dictionary.csv` |

**`aggregates.rds`**: one row per aggregate × year (525 rows); unique key `region_name, year`.
Modelled annual values, regions from 1981, World from 1990, up to 2026.

| column | meaning |
|---|---|
| `region_name` | 7 World Bank regions (same spelling as in `surveys`), `World`, `World (excluding China)`, `World (excluding India)`, 2 SSA subregions |
| `type` | `region`, `world`, `other` |
| `is_projection` | TRUE for 2025–26 (World Bank projections) |
| `pct_below_1` … `pct_below_40` | as above |
| `child_mortality` | World only; OWID has no World Bank region aggregates for it |

**`china.rds`**: China urban/rural (OWID × PIP), 2 × 23 years; the national series is in `surveys`.

Typical subsets and the country-vs-region join:
```r
countries <- surveys[owid_selected == TRUE]   # one series per country (forgetting this double-counts 88 country-years)
regions   <- aggregates[type == "region"]
countries[regions, on = .(region_name, year), region_pct := i.pct_below_3]
```

## Conventions
- R objects and functions in lowerCamel, classes in UpperCamel; data columns in snake_case (as in PIP and its dictionary)
- Comments in English; all text in plots in German
- data.table for data, ggplot2 for plots; `library()` directly; no `return()` at the end of functions
- Figure scripts start with `source("R/00_setup.R")` plus `readRDS()` and use `saveFigureWithData()` for the plot and its data
- Figure scripts source the shared setup and any analysis helpers locally, and read their inputs from
  `data_clean/`. `run_all.R` runs them in alphabetical order, each in its own environment.

## Interpretation caveats
- Country values exist only for survey years. Regional and world values are modelled
  (extrapolated with growth data, population-weighted, 2025–26 projected).
- Income- and consumption-based rates are not directly comparable; OWID picks one per country-year.
- `survey_comparability` marks breaks within a country's series; changes across breaks are not clean trends.
