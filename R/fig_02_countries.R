source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
source("R/02_country_comparison.R", local = TRUE, encoding = "UTF-8")
surveys <- readRDS("data_clean/surveys.rds")
aggregates <- readRDS("data_clean/aggregates.rds")
regions <- aggregates[type == "region" & !is_projection,
                      .(region_name, year, pct_below_3)]
firstYear <- 1990L
lastYear <- 2024L
observations <- comparableSurveys(surveys, firstYear, lastYear)
intervals <- surveyIntervals(observations)
stopifnot(nrow(intervals) > 0L)
periods <- comparePeriods(intervals)
commonPeriod <- periods[selected == TRUE]
common <- selectCommonSeries(intervals, commonPeriod)
full <- selectLongestSeries(intervals)
stopifnot(nrow(common) == commonPeriod$countries,
          !anyDuplicated(common$country_code), !anyDuplicated(full$country_code))

writeCheck(periods, "country_common_period_candidates")
writeCheck(observations[, .(country_code, region_name, year, welfare_type, spell_id,
                            survey_comparability, survey_acronym, survey_year, headcount)],
           "country_comparable_survey_rows")
intervalKeys <- c("country_code", "welfare_type", "spell_id", "start_year", "end_year")
intervals[, c("selected_common", "selected_full") := FALSE]
intervals[common, on = intervalKeys, selected_common := TRUE]
intervals[full, on = intervalKeys, selected_full := TRUE]
writeCheck(intervals, "country_selection")
writeCheck(data.table(
  scenario = c("common", "full"), scope_start = c(commonPeriod$start_year, firstYear),
  scope_end = c(commonPeriod$end_year, lastYear), shared_endpoints = c(TRUE, FALSE),
  minimum_surveys = 2L, countries = c(nrow(common), nrow(full))
), "country_scenarios")

selected <- rbindlist(list(common = common, full = full), idcol = "scenario")
selected[regions, on = .(region_name, start_year = year), region_start_pct := i.pct_below_3]
selected[regions, on = .(region_name, end_year = year), region_end_pct := i.pct_below_3]
stopifnot(!anyNA(selected[, .(region_start_pct, region_end_pct)]))
selected[, change_pp := end_pct - start_pct]
selected[, annual_change_pp := change_pp / years_elapsed]
selected[, c("relative_change_pct", "annual_relative_change_pct") := NA_real_]
selected[start_pct > 0, c("relative_change_pct", "annual_relative_change_pct") := .(
  100 * change_pp / start_pct,
  100 * expm1(log(end_pct / start_pct) / years_elapsed)
)]
selected[, region_change_pp := region_end_pct - region_start_pct]
selected[, region_annual_change_pp := region_change_pp / years_elapsed]
selected[, countertrend := change_pp * region_change_pp < 0]
writeCheck(selected[, .(countries = .N), by = .(scenario, region_name)], "country_selection_counts")

# Rank total and annual changes in percentage points and in relative percent.
metricColumns <- c("change_pp", "relative_change_pct", "annual_change_pp", "annual_relative_change_pct")
writeCheck(selected[, c("scenario", "country_code", "country_name", "region_name", "welfare_type",
                        "start_year", "end_year", "years_elapsed", "n_surveys", "start_pct", "end_pct",
                        metricColumns), with = FALSE], "country_change_metrics")
ranking <- melt(selected, id.vars = setdiff(names(selected), metricColumns),
                measure.vars = metricColumns, variable.name = "metric", value.name = "value")
ranking[, rank_decline := frank(value, ties.method = "min", na.last = "keep"), by = .(scenario, metric)]
ranking[, rank_increase := frank(-value, ties.method = "min", na.last = "keep"), by = .(scenario, metric)]
writeCheck(ranking, "country_change_rankings")

common <- selected[scenario == "common"]
full <- selected[scenario == "full"]
surveyBands <- c("2", "3", "4", "5", "6–9", "10–19", "20+")
full[, survey_band := factor(fcase(n_surveys >= 20L, "20+", n_surveys >= 10L, "10–19",
                                   n_surveys >= 6L, "6–9", default = NA_character_),
                             levels = surveyBands)]
full[n_surveys < 6L, survey_band := as.character(n_surveys)]
countryScope <- unique(surveys[year %between% c(firstYear, lastYear),
                               .(country_code, country_name, region_name)])
countryScope[, in_common_period := country_code %in% common$country_code]
membership <- merge(countryScope, full[, .(country_code, welfare_type, spell_id, start_year, end_year,
                                           n_surveys, survey_band)], by = "country_code", all.x = TRUE)
membership[, has_comparable_series := !is.na(n_surveys)]
writeCheck(membership, "country_scenario_membership")

# Show at most five countries in each direction, ordered by the total change.
# Country code breaks any ties at the display cutoff.
extremeChanges <- rbindlist(list(
  head(common[change_pp < 0][order(change_pp, country_code)], 5L),
  head(common[change_pp > 0][order(-change_pp, country_code)], 5L)
))
setorder(extremeChanges, change_pp, country_code)
extremeChanges[, country_label := factor(country_name, levels = country_name)]
# Overleaf title: Größte Rückgänge und Anstiege der Armutsquote
# Overleaf caption: Gemeinsame tatsächliche Anfangs- und Endjahre · bis zu fünf Länder je Richtung
plot <- ggplot(extremeChanges, aes(change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  labs(x = sprintf("Gesamtänderung %d–%d (Prozentpunkte)", commonPeriod$start_year, commonPeriod$end_year),
       y = NULL)
saveFigureWithData(plot, extremeChanges, "02_laendervergleich", width = 21, height = 14)

# Give priority to clear movements on both sides. Take at most one case per region.
counterCases <- common[countertrend == TRUE]
counterCases[, strength_pp := pmin(abs(change_pp), abs(region_change_pp))]
setorder(counterCases, -strength_pp, country_code)
cases <- head(counterCases[!duplicated(region_name)], 3L)
writeCheck(cases, "countertrend_selection")

caseIntervals <- cases[, .(country_code, country_name, region_name, welfare_type, start_year, end_year)]
nationalCase <- merge(surveys, caseIntervals[, .(country_code, welfare_type, start_year, end_year)],
                      by = c("country_code", "welfare_type"))
nationalCase <- nationalCase[year >= start_year & year <= end_year,
  .(country_code, country_name, region_name, year, welfare_type, survey_year, survey_acronym,
    survey_comparability, poverty_pct = 100 * headcount, series = "national")]
regionalCase <- merge(regions, caseIntervals[, .(country_code, country_name, region_name,
                                                 start_year, end_year)], by = "region_name")
regionalCase <- regionalCase[year >= start_year & year <= end_year,
  .(country_code, country_name, region_name, year, poverty_pct = pct_below_3, series = "region")]
writeCheck(rbindlist(list(nationalCase, regionalCase), fill = TRUE), "countertrend_year_series")

caseEndpoints <- rbindlist(list(
  cases[, .(country_code, country_name, region_name, start_year, end_year, series = "national",
            series_label = country_name, start_pct, end_pct)],
  cases[, .(country_code, country_name, region_name, start_year, end_year, series = "region",
            series_label = gsub("[[:space:]]+", " ", regionLabels[region_name]),
            start_pct = region_start_pct, end_pct = region_end_pct)]
))
caseData <- melt(caseEndpoints, id.vars = setdiff(names(caseEndpoints), c("start_pct", "end_pct")),
                 measure.vars = c("start_pct", "end_pct"), variable.name = "endpoint",
                 value.name = "poverty_pct")
caseData[, position := fifelse(endpoint == "start_pct", 1, 2)]
caseData[, year := fifelse(endpoint == "start_pct", start_year, end_year)]
caseData[, series_label := vapply(series_label, function(label) {
  paste(strwrap(label, width = 17), collapse = intToUtf8(10L))
}, character(1L))]
caseData[, case_label := factor(sprintf("%s (%d–%d)", country_name, start_year, end_year),
                                levels = sprintf("%s (%d–%d)", cases$country_name,
                                                 cases$start_year, cases$end_year))]
# Overleaf title: Beispiele für eine gegenläufige Armutsentwicklung
# Overleaf caption: Land und modellierte Regionalquote zu denselben Endjahren · bis zu drei Regionen
# Case score: the smaller absolute change of the country and region. One case per region, descending score.
plot <- ggplot(caseData, aes(position, poverty_pct, group = series)) +
  geom_line(aes(linetype = series), show.legend = FALSE) +
  geom_point() +
  geom_text(data = caseData[series == "national" & endpoint == "start_pct"],
            aes(label = series_label), hjust = 1, nudge_x = -0.07, size = 3) +
  geom_text(data = caseData[series == "region" & endpoint == "end_pct"],
            aes(label = series_label), hjust = 0, nudge_x = 0.07, size = 3) +
  scale_x_continuous(limits = c(0, 3.3), breaks = c(1, 2), labels = c("Anfang", "Ende")) +
  expand_limits(y = 0) +
  labs(x = NULL, y = "Armutsquote (%)")
if (nrow(cases)) plot <- plot + facet_wrap(~ case_label, nrow = 1)
saveFigureWithData(plot, caseData, "03_regionaler_gegenlauf", width = 30, height = 11)

# Count countries by exact survey frequency, and retain every count from 2 onwards in the audit.
exactCounts <- full[, .(countries = .N, median_years = median(years_elapsed)), by = n_surveys]
exactCounts <- merge(data.table(n_surveys = seq.int(2L, max(full$n_surveys))), exactCounts,
                     by = "n_surveys", all.x = TRUE)
exactCounts[is.na(countries), countries := 0L]
exactCounts[, countries_with_at_least := rev(cumsum(rev(countries)))]
writeCheck(exactCounts, "country_survey_counts")

coverage <- full[, .(countries = .N, median_years = median(years_elapsed)), by = survey_band]
coverage <- merge(data.table(survey_band = factor(surveyBands, levels = surveyBands)), coverage,
                  by = "survey_band", all.x = TRUE)
coverage[is.na(countries), countries := 0L]
coverage <- coverage[order(survey_band)]
coverage[, duration_label := fifelse(is.na(median_years), "–", labelNum(median_years))]
coverage[, row := .I]
# Overleaf title: Wie viele Länderreihen haben 2, 3, 4, 5 oder mehr Erhebungen?
# Overleaf caption: Je Land die längste vergleichbare Reihe im Zeitraum 1990–2024 · Gruppen sind disjunkt
plot <- ggplot(coverage, aes(y = row)) +
  geom_text(aes(x = 0, label = survey_band), hjust = 0) +
  geom_text(aes(x = 1.45, label = countries), hjust = 1) +
  geom_text(aes(x = 2.9, label = duration_label), hjust = 1) +
  annotate("text", x = c(0, 1.45, 2.9), y = -0.07,
           label = c("Erhebungen je Reihe", "Länder", "Dauer (Jahre)\nMedian"),
           hjust = c(0, 1, 1), fontface = "bold") +
  annotate("segment", x = 0, xend = 2.9, y = 0.52, yend = 0.52, linewidth = 0.3) +
  scale_x_continuous(limits = c(-0.02, 2.92)) +
  scale_y_reverse(limits = c(nrow(coverage) + 0.4, -0.75))
coverageName <- "04_laenderauswahl_sensitivitaet"
saveFigureWithData(plot, coverage, coverageName, width = 13, height = 6.7, plotTheme = theme_void())
writeLines(enc2utf8(c(
  "\\begin{tabular}{@{}lrr@{}}",
  "Erhebungen je Reihe & Länder & Dauer (Jahre), Median \\\\",
  "\\hline",
  sprintf("%s & %d & %s \\\\", sub("–", "--", coverage$survey_band), coverage$countries,
          coverage$duration_label),
  "\\end{tabular}"
)), file.path("output/figures", paste0(coverageName, ".tex")), useBytes = TRUE)

full[, group_median_pp := median(annual_change_pp), by = survey_band]
medians <- unique(full[, .(survey_band, group_median_pp)])
# Overleaf title: Wie unterscheiden sich die jährlichen Armutsveränderungen nach Zahl der Erhebungen?
# Overleaf caption: Ein Punkt je Land · schwarze Rauten zeigen den Gruppenmedian · Intervall je Land unterschiedlich
plot <- ggplot(full, aes(annual_change_pp, survey_band)) +
  geom_vline(xintercept = 0) +
  geom_point(alpha = 0.35, position = position_jitter(width = 0, height = 0.18, seed = 1L)) +
  geom_point(data = medians, aes(x = group_median_pp), colour = "black", shape = 18, size = 2.8) +
  scale_y_discrete(limits = rev(surveyBands), drop = FALSE) +
  labs(x = "Durchschnittliche Änderung pro Jahr (Prozentpunkte)", y = "Erhebungen je Länderreihe")
saveFigureWithData(plot, full, "04b_laender_je_auswahlregel", width = 22, height = 13)

# Show the three largest increases under either measure, on the same eligible countries.
positiveChanges <- common[change_pp > 0 & !is.na(relative_change_pct)]
relativeCountries <- unique(c(
  head(positiveChanges[order(-change_pp, country_code), country_code], 3L),
  head(positiveChanges[order(-relative_change_pct, country_code), country_code], 3L)
))
relativeData <- ranking[scenario == "common" & country_code %in% relativeCountries &
                         metric %in% c("change_pp", "relative_change_pct") & !is.na(value)]
startLabel <- scales::label_number(accuracy = 0.01, decimal.mark = ",", suffix = " %")
relativeData[, country_label := sprintf("%s (Start: %s)", country_name,
                                       fifelse(start_pct < 0.01, "< 0,01 %", startLabel(start_pct)))]
relativeOrder <- relativeData[metric == "change_pp"][order(value, country_code), country_label]
relativeData[, country_label := factor(country_label, levels = relativeOrder)]
relativeData[, metric_label := factor(metric, levels = c("change_pp", "relative_change_pct"),
                                       labels = c("Prozentpunkte", "Relativ zum Start (%)"))]
# Overleaf title: Welcher Anstieg ist in Prozentpunkten und relativ am größten?
# Overleaf caption: Dieselben Länder und Endjahre in beiden Feldern · Anfangsquote beim Land
plot <- ggplot(relativeData, aes(value, country_label)) +
  geom_col() +
  facet_wrap(~ metric_label, scales = "free_x") +
  labs(x = NULL, y = NULL)
saveFigureWithData(plot, relativeData, "05_absolut_und_relativ", width = 23, height = 12)

# Compare all four measures on the same countries from the longest-series analysis.
# Select the strongest rise and fall by each measure among the rows with a positive initial quote.
leaderCandidates <- ranking[scenario == "full" & start_pct > 0 & !is.na(value) & value != 0]
leaderCandidates[, direction := sign(value)]
leaderCandidates[, magnitude := abs(value)]
setorder(leaderCandidates, metric, direction, -magnitude, country_code)
illustrated <- leaderCandidates[!duplicated(leaderCandidates, by = c("metric", "direction")),
                                unique(country_code)]

timeData <- full[country_code %in% illustrated,
  c("country_code", "country_name", "start_year", "end_year", "years_elapsed",
    "start_pct", "end_pct", metricColumns), with = FALSE]
setorder(timeData, change_pp, country_code)
timeData[, interval_label := sprintf("%d–%d (%d J.)", start_year, end_year, years_elapsed)]
timeData[, row := .I]

metricPositions <- setNames(c(3.0, 4.0, 5.2, 6.2), metricColumns)
metricCells <- melt(timeData, id.vars = "row", measure.vars = metricColumns,
                    variable.name = "metric", value.name = "value")
metricCells[, x_position := unname(metricPositions[as.character(metric)])]
metricCells[, value_label := scales::label_number(accuracy = 0.01, decimal.mark = ",")(value)]
metricCells[, emphasis := fifelse((value < 0 & value == min(value)) |
                                   (value > 0 & value == max(value)), "bold", "plain"),
            by = metric]
# Overleaf title: Wie ändern sich die größten Anstiege und Rückgänge je nach Kennzahl?
# Overleaf caption: Längste vergleichbare Reihe je Land · stärkster Anstieg und Rückgang pro Spalte fett
# A zero final quote yields −100 % under both relative measures, regardless of duration.
plot <- ggplot(timeData, aes(y = row)) +
  geom_text(aes(x = 0, label = country_name), hjust = 0) +
  geom_text(aes(x = 1.34, label = interval_label), hjust = 0) +
  geom_text(data = metricCells, aes(x = x_position, label = value_label, fontface = emphasis),
            hjust = 1) +
  annotate("text", x = c(0, 1.34, metricPositions), y = -0.1,
           label = c("Land", "Vergleichsjahre", "Insgesamt\n(Prozentpunkte)", "Insgesamt\n(relativ, %)",
                     "Pro Jahr\n(Prozentpunkte)", "Pro Jahr\n(relativ, %)"),
           hjust = c(0, 0, 1, 1, 1, 1), fontface = "bold") +
  annotate("segment", x = 0, xend = max(metricPositions), y = 0.61, yend = 0.61, linewidth = 0.3) +
  scale_x_continuous(limits = c(-0.08, max(metricPositions) + 0.06)) +
  scale_y_reverse(limits = c(max(1, nrow(timeData)) + 0.4, -0.8))
saveFigureWithData(plot, timeData, "06_insgesamt_und_pro_jahr",
                   width = 25, height = 3.8 + 0.55 * max(1, nrow(timeData)), plotTheme = theme_void())
