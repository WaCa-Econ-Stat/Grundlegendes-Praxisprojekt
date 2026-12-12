source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
source("R/02_country_comparison.R", local = TRUE, encoding = "UTF-8")
surveys <- readRDS("data_clean/surveys.rds")
aggregates <- readRDS("data_clean/aggregates.rds")
regions <- aggregates[type == "region" & !is_projection,
                      .(region_name, year, pct_below_3)]
observations <- comparableSurveys(surveys, analysisYears[1L], analysisYears[2L])
intervals <- surveyIntervals(observations)
stopifnot(nrow(intervals) > 0L)
rules <- data.table(
  scenario = c("full", "min_surveys", "min_years"),
  minimum_surveys = c(2L, 4L, 2L),
  minimum_years = c(1L, 1L, 10L)
)
selections <- setNames(lapply(seq_len(nrow(rules)), function(i) {
  selectLongestSeries(intervals, rules$minimum_surveys[i], rules$minimum_years[i])
}), rules$scenario)

writeCheck(observations[, .(country_code, region_name, year, welfare_type, spell_id,
                            survey_comparability, survey_acronym, survey_year, headcount)],
           "country_comparable_survey_rows")
intervalKeys <- c("country_code", "welfare_type", "spell_id", "start_year", "end_year")
for (scenarioName in names(selections)) {
  selectionFlag <- paste0("selected_", scenarioName)
  intervals[, (selectionFlag) := FALSE]
  intervals[selections[[scenarioName]], on = intervalKeys, (selectionFlag) := TRUE]
}
writeCheck(intervals, "country_selection")

selected <- rbindlist(selections, idcol = "scenario")
stopifnot(!anyDuplicated(selected, by = c("scenario", "country_code")))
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
scenarioSummary <- selected[, .(countries = .N, regions = uniqueN(region_name)), by = scenario]
scenarioSummary <- merge(rules[, .(scenario, minimum_surveys, minimum_years)],
                         scenarioSummary, by = "scenario", all.x = TRUE, sort = FALSE)
scenarioSummary[is.na(countries), c("countries", "regions") := 0L]
scenarioSummary[, `:=`(scope_start = analysisYears[1L], scope_end = analysisYears[2L])]
writeCheck(scenarioSummary, "country_scenarios")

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

full <- selected[scenario == "full"]
surveyBands <- c("2", "3", "4", "5", "6–9", "10–19", "20+")
full[, survey_band := factor(fcase(n_surveys >= 20L, "20+", n_surveys >= 10L, "10–19",
                                   n_surveys >= 6L, "6–9", default = NA_character_),
                             levels = surveyBands)]
full[n_surveys < 6L, survey_band := as.character(n_surveys)]
countryScope <- unique(surveys[year %between% analysisYears,
                               .(country_code, country_name, region_name)])
countryScope[, in_min_surveys := country_code %in% selections$min_surveys$country_code]
countryScope[, in_min_years := country_code %in% selections$min_years$country_code]
membership <- merge(countryScope, full[, .(country_code, welfare_type, spell_id, start_year, end_year,
                                           n_surveys, survey_band)], by = "country_code", all.x = TRUE)
membership[, has_comparable_series := !is.na(n_surveys)]
writeCheck(membership, "country_scenario_membership")

# Ranking data shared by the worldwide and regional charts.
# Take at most five rises and five falls. Country code breaks any ties.
selectExtremes <- function(rows, measure) {
  rbindlist(list(
    head(rows[get(measure) < 0][order(get(measure), country_code)], 5L),
    head(rows[get(measure) > 0][order(-get(measure), country_code)], 5L)
  ))
}

labelExtremes <- function(rows, measure) {
  rows <- copy(rows)
  setorderv(rows, c(measure, "country_code"))
  rows[, country_label := sprintf("%s (%d–%d)", country_name, start_year, end_year)]
  rows[, country_label := factor(country_label, levels = country_label)]
  rows[, change_label := scales::label_number(accuracy = 0.01, decimal.mark = ",")(get(measure))]
  rows
}

ruleMinima <- rules[, .(scenario, minimum_surveys, minimum_years)]
annualLeaders <- selected[, selectExtremes(.SD, "annual_change_pp"), by = scenario]
annualLeaders <- merge(annualLeaders, ruleMinima, by = "scenario", sort = FALSE)
totalLeaders <- selected[, selectExtremes(.SD, "change_pp"), by = scenario]
totalLeaders <- merge(totalLeaders, ruleMinima, by = "scenario", sort = FALSE)
annualLimits <- range(c(0, annualLeaders$annual_change_pp))
totalLimits <- range(c(0, totalLeaders$change_pp))

regionCounts <- full[, .(countries = .N), by = region_name]
regionCounts[, panel := sprintf("%s (n = %d)", regionLabels[region_name], countries)]
regionPanels <- setNames(regionCounts$panel, regionCounts$region_name)

# Worldwide annual ranking
countryAnnual <- labelExtremes(annualLeaders[scenario == "full"], "annual_change_pp")
plotAnnual <- ggplot(countryAnnual, aes(annual_change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(annual_change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = annualLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote (Prozentpunkte pro Jahr)", y = NULL)
plotAnnual
saveFigureWithData(plotAnnual, countryAnnual, "02_laendervergleich",
                   width = 23, height = 14, plotTheme = NULL)

# Worldwide total ranking
countryTotal <- labelExtremes(totalLeaders[scenario == "full"], "change_pp")
plotTotal <- ggplot(countryTotal, aes(change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = totalLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote insgesamt (Prozentpunkte)", y = NULL)
plotTotal
saveFigureWithData(plotTotal, countryTotal, "02_laendervergleich_gesamt",
                   width = 23, height = 14, plotTheme = NULL)

# Annual ranking with at least four surveys
surveyAnnual <- labelExtremes(annualLeaders[scenario == "min_surveys"], "annual_change_pp")
plotSurveyAnnual <- ggplot(surveyAnnual, aes(annual_change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(annual_change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = annualLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote (Prozentpunkte pro Jahr)", y = NULL)
plotSurveyAnnual
saveFigureWithData(plotSurveyAnnual, surveyAnnual, "04b_mindestzahl_erhebungen",
                   width = 23, height = 14, plotTheme = NULL)

# Total ranking with at least four surveys
surveyTotal <- labelExtremes(totalLeaders[scenario == "min_surveys"], "change_pp")
plotSurveyTotal <- ggplot(surveyTotal, aes(change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = totalLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote insgesamt (Prozentpunkte)", y = NULL)
plotSurveyTotal
saveFigureWithData(plotSurveyTotal, surveyTotal, "04b_mindestzahl_erhebungen_gesamt",
                   width = 23, height = 14, plotTheme = NULL)

# Annual ranking with at least ten years
durationAnnual <- labelExtremes(annualLeaders[scenario == "min_years"], "annual_change_pp")
plotDurationAnnual <- ggplot(durationAnnual, aes(annual_change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(annual_change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = annualLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote (Prozentpunkte pro Jahr)", y = NULL)
plotDurationAnnual
saveFigureWithData(plotDurationAnnual, durationAnnual, "04c_mindestdauer",
                   width = 23, height = 14, plotTheme = NULL)

# Total ranking with at least ten years
durationTotal <- labelExtremes(totalLeaders[scenario == "min_years"], "change_pp")
plotDurationTotal <- ggplot(durationTotal, aes(change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(change_pp < 0, 1.15, -0.15)),
            size = 3) +
  scale_x_continuous(limits = totalLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  labs(x = "Änderung der Armutsquote insgesamt (Prozentpunkte)", y = NULL)
plotDurationTotal
saveFigureWithData(plotDurationTotal, durationTotal, "04c_mindestdauer_gesamt",
                   width = 23, height = 14, plotTheme = NULL)

# Annual ranking by region
regionalAnnual <- full[, selectExtremes(.SD, "annual_change_pp"), by = region_name]
regionalAnnual <- labelExtremes(regionalAnnual, "annual_change_pp")
regionalAnnual[, region_name := factor(region_name, levels = names(regionLabels))]
plotRegionalAnnual <- ggplot(regionalAnnual, aes(annual_change_pp, country_label)) +
  geom_col(width = 0.7) +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(annual_change_pp < 0, 1.15, -0.15)),
            size = 2.8) +
  scale_x_continuous(limits = annualLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  facet_wrap(~ region_name, scales = "free_y", ncol = 3, labeller = as_labeller(regionPanels)) +
  labs(x = "Änderung der Armutsquote (Prozentpunkte pro Jahr)", y = NULL,
       title = "Größte Rückgänge und Anstiege je Weltbankregion",
       subtitle = "Bis zu fünf Länder je Richtung, 1990 bis 2024")
plotRegionalAnnual
saveFigureWithData(plotRegionalAnnual, regionalAnnual, "02_laendervergleich_regionen",
                   width = 39, height = 27, plotTheme = NULL)

# Total ranking by region
regionalTotal <- full[, selectExtremes(.SD, "change_pp"), by = region_name]
regionalTotal <- labelExtremes(regionalTotal, "change_pp")
regionalTotal[, region_name := factor(region_name, levels = names(regionLabels))]
plotRegionalTotal <- ggplot(regionalTotal, aes(change_pp, country_label)) +
  geom_col(width = 0.7) +
  geom_vline(xintercept = 0) +
  geom_text(aes(label = change_label, hjust = fifelse(change_pp < 0, 1.15, -0.15)),
            size = 2.8) +
  scale_x_continuous(limits = totalLimits, labels = labelNum, expand = expansion(mult = 0.10)) +
  facet_wrap(~ region_name, scales = "free_y", ncol = 3, labeller = as_labeller(regionPanels)) +
  labs(x = "Änderung der Armutsquote insgesamt (Prozentpunkte)", y = NULL,
       title = "Größte Rückgänge und Anstiege je Weltbankregion",
       subtitle = "Bis zu fünf Länder je Richtung, 1990 bis 2024")
plotRegionalTotal
saveFigureWithData(plotRegionalTotal, regionalTotal, "02_laendervergleich_regionen_gesamt",
                   width = 39, height = 27, plotTheme = NULL)


# Give priority to clear movements on both sides. Take at most one case per region.
counterCases <- full[countertrend == TRUE]
counterCases[, strength_annual_pp := pmin(abs(annual_change_pp), abs(region_annual_change_pp))]
setorder(counterCases, -strength_annual_pp, country_code)
cases <- head(counterCases[!duplicated(region_name)], 3L)
writeCheck(cases, "countertrend_selection")

caseIntervals <- cases[, .(country_code, country_name, region_name, welfare_type, spell_id, start_year, end_year)]
nationalCase <- merge(observations, caseIntervals[, .(country_code, welfare_type, spell_id, start_year, end_year)],
                      by = c("country_code", "welfare_type", "spell_id"))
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
# Overleaf caption: Land und Region werden jeweils in denselben beiden Jahren verglichen.
# Case score: the smaller absolute annual change of the country and region. One case per region.
plotCountertrend <- ggplot(caseData, aes(position, poverty_pct, group = series)) +
  geom_line(aes(linetype = series), show.legend = FALSE) +
  geom_point() +
  geom_text(data = caseData[series == "national" & endpoint == "start_pct"],
            aes(label = series_label), hjust = 1, nudge_x = -0.07, size = 3) +
  geom_text(data = caseData[series == "region" & endpoint == "end_pct"],
            aes(label = series_label), hjust = 0, nudge_x = 0.07, size = 3) +
  scale_x_continuous(limits = c(0, 3.3), breaks = c(1, 2), labels = c("Anfang", "Ende")) +
  expand_limits(y = 0) +
  labs(x = NULL, y = "Armutsquote (%)")
if (nrow(cases)) plotCountertrend <- plotCountertrend + facet_wrap(~ case_label, nrow = 1)
plotCountertrend
saveFigureWithData(plotCountertrend, caseData, "03_regionaler_gegenlauf",
                   width = 30, height = 11, plotTheme = NULL)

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
# Overleaf caption: Je Land zählt die längste vergleichbare Reihe zwischen 1990 und 2024.
plotCoverage <- ggplot(coverage, aes(y = row)) +
  geom_text(aes(x = 0, label = survey_band), hjust = 0) +
  geom_text(aes(x = 1.45, label = countries), hjust = 1) +
  geom_text(aes(x = 2.9, label = duration_label), hjust = 1) +
  annotate("text", x = c(0, 1.45, 2.9), y = -0.07,
           label = c("Erhebungen je Land", "Zahl der Länder", "Abstand in Jahren (Median)"),
           hjust = c(0, 1, 1), fontface = "bold") +
  annotate("segment", x = 0, xend = 2.9, y = 0.52, yend = 0.52, linewidth = 0.3) +
  scale_x_continuous(limits = c(-0.02, 2.92)) +
  scale_y_reverse(limits = c(nrow(coverage) + 0.4, -0.75)) +
  theme_void()
plotCoverage
coverageName <- "04_laenderauswahl_sensitivitaet"
saveFigureWithData(plotCoverage, coverage, coverageName, width = 17, height = 6.7, plotTheme = NULL)
writeLines(enc2utf8(c(
  "\\begin{tabular}{@{}lrr@{}}",
  "Erhebungen je Land & Zahl der Länder & Abstand in Jahren (Median) \\\\",
  "\\hline",
  sprintf("%s & %d & %s \\\\", sub("–", "--", coverage$survey_band), coverage$countries,
          coverage$duration_label),
  "\\end{tabular}"
)), file.path("output/figures", paste0(coverageName, ".tex")), useBytes = TRUE)

# Show the three largest increases under either measure, on the same eligible countries.
positiveChanges <- full[change_pp > 0 & !is.na(relative_change_pct)]
relativeCountries <- unique(c(
  head(positiveChanges[order(-change_pp, country_code), country_code], 3L),
  head(positiveChanges[order(-relative_change_pct, country_code), country_code], 3L)
))
relativeData <- ranking[scenario == "full" & country_code %in% relativeCountries &
                         metric %in% c("change_pp", "relative_change_pct") & !is.na(value)]
startLabel <- scales::label_number(accuracy = 0.01, decimal.mark = ",", suffix = " %")
relativeData[, country_label := sprintf("%s (Start: %s)", country_name,
                                       fifelse(start_pct < 0.01, "< 0,01 %", startLabel(start_pct)))]
relativeOrder <- relativeData[metric == "change_pp"][order(value, country_code), country_label]
relativeData[, country_label := factor(country_label, levels = relativeOrder)]
relativeData[, metric_label := factor(metric, levels = c("change_pp", "relative_change_pct"),
                                       labels = c("Prozentpunkte", "Relativ zum Start (%)"))]
# Overleaf title: Welcher Anstieg ist in Prozentpunkten und relativ am größten?
# Overleaf caption: Beide Felder verwenden dieselben Länderreihen. Die Anfangsquote steht beim Ländernamen.
plotRelativeIncreases <- ggplot(relativeData, aes(value, country_label)) +
  geom_col() +
  facet_wrap(~ metric_label, scales = "free_x") +
  labs(x = NULL, y = NULL)
plotRelativeIncreases
saveFigureWithData(plotRelativeIncreases, relativeData, "05_absolut_und_relativ",
                   width = 23, height = 12, plotTheme = NULL)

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
timeData[, country_label := sprintf("%s (%d–%d)", country_name, start_year, end_year)]
timeData[, country_label := factor(country_label, levels = rev(country_label))]

metricPoints <- melt(timeData, id.vars = setdiff(names(timeData), metricColumns),
                     measure.vars = metricColumns, variable.name = "metric", value.name = "value")
metricPoints[, period_label := factor(
  fifelse(metric %in% c("change_pp", "relative_change_pct"), "Insgesamt", "Pro Jahr"),
  levels = c("Insgesamt", "Pro Jahr")
)]
metricPoints[, unit := fifelse(metric %in% c("change_pp", "annual_change_pp"),
                                "Prozentpunkte", "Relativ (%)")]

# Overleaf title (06): Wie unterscheiden sich die Änderungen in Prozentpunkten insgesamt und pro Jahr?
# Overleaf title (06b): Wie unterscheiden sich die relativen Änderungen insgesamt und pro Jahr?
# Overleaf caption: Beide Grafiken verwenden die längste vergleichbare Reihe je Land.
# Each panel has its own x scale. A final quote of zero gives −100 % for both relative measures.
absoluteData <- metricPoints[unit == "Prozentpunkte"]
plotAbsoluteChanges <- ggplot(absoluteData, aes(value, country_label)) +
  geom_vline(xintercept = 0, colour = "grey40") +
  geom_point(size = 2.8) +
  facet_wrap(~ period_label, scales = "free_x", nrow = 1) +
  labs(x = "Änderung (Prozentpunkte)", y = NULL)
plotAbsoluteChanges
saveFigureWithData(plotAbsoluteChanges, absoluteData, "06_insgesamt_und_pro_jahr",
                   width = 23, height = 11, plotTheme = NULL)

relativeTimeData <- metricPoints[unit == "Relativ (%)"]
plotRelativeChanges <- ggplot(relativeTimeData, aes(value, country_label)) +
  geom_vline(xintercept = 0, colour = "grey40") +
  geom_point(size = 2.8) +
  facet_wrap(~ period_label, scales = "free_x", nrow = 1) +
  labs(x = "Änderung (Relativ (%))", y = NULL)
plotRelativeChanges
saveFigureWithData(plotRelativeChanges, relativeTimeData, "06b_relativ_insgesamt_und_pro_jahr",
                   width = 23, height = 11, plotTheme = NULL)
