source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
source("R/02_country_comparison.R", local = TRUE, encoding = "UTF-8")
surveys <- readRDS("data_clean/surveys.rds")
aggregates <- readRDS("data_clean/aggregates.rds")
regions <- aggregates[type == "region" & !is_projection,
                      .(region_name, year, pct_below_3)]
scenarios <- data.table(
  id = c("two_surveys", "baseline", "four_surveys", "one_year", "exact_years"),
  tolerance = c(2L, 2L, 2L, 1L, 0L), minimum_surveys = c(2L, 3L, 4L, 3L, 3L),
  label = c("±2 Jahre, min. 2", "±2 Jahre, min. 3", "±2 Jahre, min. 4",
            "±1 Jahr, min. 3", "Exakte Jahre, min. 3")
)
targetStart <- 2010L
targetEnd <- 2020L
minimumYears <- 8L
scenarios[, c("target_start", "target_end", "minimum_years") := .(targetStart, targetEnd, minimumYears)]
candidates <- compareCountries(surveys, scenarios, targetStart, targetEnd, minimumYears)
writeCheck(scenarios, "country_scenarios")
writeCheck(candidates, "country_selection")
writeCheck(candidates[, .N, by = .(scenario, region_name, decision)], "country_selection_counts")

selected <- candidates[decision == "included"]
stopifnot(nrow(selected[scenario == "baseline"]) > 0L,
          !anyDuplicated(selected, by = c("scenario", "country_code")))
selected[regions, on = .(region_name, start_year = year), region_start_pct := i.pct_below_3]
selected[regions, on = .(region_name, end_year = year), region_end_pct := i.pct_below_3]
stopifnot(!anyNA(selected[, .(region_start_pct, region_end_pct)]))
selected[, change_pp := end_pct - start_pct]
selected[, annual_change_pp := change_pp / years_elapsed]
selected[, relative_change_pct := NA_real_]
selected[start_pct > 0, relative_change_pct := 100 * change_pp / start_pct]
selected[, region_change_pp := region_end_pct - region_start_pct]
selected[, region_annual_change_pp := region_change_pp / years_elapsed]
selected[, countertrend := change_pp * region_change_pp < 0]

# Rank the same eligible rows separately by total and annual change in each scenario.
metricColumns <- c("change_pp", "annual_change_pp", "relative_change_pct")
ranking <- melt(selected, id.vars = setdiff(names(selected), metricColumns),
                measure.vars = metricColumns, variable.name = "metric", value.name = "value")
ranking[, rank_decline := frank(value, ties.method = "min", na.last = "keep"), by = .(scenario, metric)]
ranking[, rank_increase := frank(-value, ties.method = "min", na.last = "keep"), by = .(scenario, metric)]
writeCheck(ranking, "country_change_rankings")

baseline <- selected[scenario == "baseline"]
baselineChoice <- baseline[, .(country_code, baseline_start = start_year, baseline_end = end_year,
                               baseline_method = welfare_type)]
membership <- merge(
  CJ(scenario = scenarios$id, country_code = sort(unique(selected$country_code))),
  selected[, .(scenario, country_code, start_year, end_year, welfare_type, included = TRUE)],
  by = c("scenario", "country_code"), all.x = TRUE
)
membership <- merge(membership, baselineChoice, by = "country_code", all.x = TRUE)
membership[is.na(included), included := FALSE]
membership[, in_baseline := !is.na(baseline_start)]
membership[included & in_baseline, changed_series := start_year != baseline_start |
             end_year != baseline_end | welfare_type != baseline_method]
writeCheck(membership, "country_scenario_membership")

# Show at most five countries in each direction, ordered by the total change.
# Country code breaks any ties at the display cutoff.
extremeChanges <- rbindlist(list(
  head(baseline[change_pp < 0][order(change_pp, country_code)], 5L),
  head(baseline[change_pp > 0][order(-change_pp, country_code)], 5L)
))
setorder(extremeChanges, change_pp, country_code)
extremeChanges[, country_label := factor(country_name, levels = country_name)]
# Overleaf title: Größte Rückgänge und Anstiege der Armutsquote
# Overleaf caption: Erhebungen um 2010 und 2020 · Bis zu fünf Länder je Richtung aus dem Basisvergleich
plot <- ggplot(extremeChanges, aes(change_pp, country_label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  labs(x = "Gesamtänderung (Prozentpunkte)", y = NULL)
saveFigureWithData(plot, extremeChanges, "02_laendervergleich", width = 21, height = 14)

# Use the largest absolute countertrend, with country code as a stable tie breaker.
counterCases <- baseline[countertrend == TRUE][order(-abs(change_pp), country_code)]
counterCode <- head(counterCases$country_code, 1L)
case <- baseline[country_code %in% counterCode]
caseColumns <- c("country_code", "country_name", "region_name", "year", "welfare_type",
                 "survey_year", "survey_acronym", "survey_comparability", "poverty_pct", "series")
nationalCase <- merge(surveys, case[, .(country_code, welfare_type, start_year, end_year)],
                      by = c("country_code", "welfare_type"))
nationalCase <- nationalCase[year >= start_year & year <= end_year,
  .(country_code, country_name, region_name, year, welfare_type, survey_year, survey_acronym,
    survey_comparability, poverty_pct = 100 * headcount, series = "Nationale Erhebung")]
regionalCase <- merge(regions, case[, .(region_name, start_year, end_year)], by = "region_name")
regionalCase <- regionalCase[year >= start_year & year <= end_year,
  .(region_name, year, poverty_pct = pct_below_3, series = "Modellierte Regionalquote")]
caseData <- rbindlist(list(nationalCase, regionalCase), fill = TRUE)
setcolorder(caseData, caseColumns)
writeCheck(case, "countertrend_selection")
writeCheck(caseData, "countertrend_year_series")

# Use exactly the same interval for the national and regional changes.
caseChanges <- rbindlist(list(
  case[, .(country_code, region_name, start_year, end_year, label = country_name,
           series = "national", start_pct, end_pct, change_pp)],
  case[, .(country_code, region_name, start_year, end_year, label = regionLabels[region_name],
           series = "region", start_pct = region_start_pct, end_pct = region_end_pct,
           change_pp = region_change_pp)]
))
caseChanges[, label := trimws(gsub("[[:space:]]+", " ", label))]
caseChanges[, label := factor(label, levels = rev(unique(label)))]
# Overleaf title: Verlief die Armutsentwicklung im Land und in der Region gegenläufig?
# Overleaf caption: Nationale Erhebung und modellierte Regionalquote im selben Zeitraum · Jahre in der CSV
plot <- ggplot(caseChanges, aes(change_pp, label)) +
  geom_col() +
  geom_vline(xintercept = 0) +
  labs(x = "Gesamtänderung (Prozentpunkte)", y = NULL)
saveFigureWithData(plot, caseChanges, "03_regionaler_gegenlauf", width = 23, height = 9)

coverage <- selected[, .(total_countries = .N,
                         subsaharan_countries = sum(region_name == "Sub-Saharan Africa")),
                     by = scenario]
coverage <- merge(scenarios, coverage, by.x = "id", by.y = "scenario", all.x = TRUE)
coverage[is.na(total_countries), c("total_countries", "subsaharan_countries") := .(0L, 0L)]
coverage[, scenario_label := factor(label, levels = rev(scenarios$label))]
# Overleaf title: Wie viele Länder bleiben bei jeder Auswahlregel?
plot <- ggplot(coverage, aes(total_countries, scenario_label)) +
  geom_col() +
  geom_text(aes(label = total_countries), hjust = -0.25) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.1))) +
  labs(x = "Anzahl vergleichbarer Länder", y = NULL)
saveFigureWithData(plot, coverage, "04_laenderauswahl_sensitivitaet", width = 20, height = 10)

# Show the same countries across scenarios. Add any scenario leaders outside figure 2.
totalRanks <- ranking[metric == "change_pp",
  .(scenario, country_code, country_name, value, rank_decline, rank_increase)]
totalRanks[, direction := fifelse(value < 0, "Rückgang", fifelse(value > 0, "Anstieg", NA_character_))]
scenarioLeaders <- totalRanks[(value < 0 & rank_decline == 1L) | (value > 0 & rank_increase == 1L)]
rankCountries <- unique(rbindlist(list(
  totalRanks[scenario == "baseline" & country_code %in% extremeChanges$country_code,
             .(country_code, country_name, direction)],
  scenarioLeaders[, .(country_code, country_name, direction)]
)))
rankCountries <- merge(rankCountries,
  totalRanks[scenario == "baseline", .(country_code, baseline_rank_decline = rank_decline,
                                        baseline_rank_increase = rank_increase)], by = "country_code", all.x = TRUE)
rankCountries[, baseline_rank := fifelse(direction == "Rückgang", baseline_rank_decline, baseline_rank_increase)]
setorder(rankCountries, direction, baseline_rank, country_code, na.last = TRUE)
rankDisplay <- merge(rankCountries, membership, by = "country_code", allow.cartesian = TRUE)
rankDisplay <- merge(rankDisplay, totalRanks[, .(scenario, country_code, value, rank_decline, rank_increase)],
                     by = c("scenario", "country_code"), all.x = TRUE)
rankDisplay[, rank := fifelse(direction == "Rückgang", rank_decline, rank_increase)]
rankDisplay[, rank_label := fifelse(included, as.character(rank), "–")]
rankDisplay[, country_label := factor(country_name, levels = rev(unique(rankCountries$country_name)))]
scenarioLabels <- sub(", ", "\n", scenarios$label, fixed = TRUE)
rankDisplay[, scenario_label := factor(scenarioLabels[match(scenario, scenarios$id)], levels = scenarioLabels)]
rankDisplay[, direction := factor(direction, levels = c("Rückgang", "Anstieg"))]
# Overleaf title: Welche Länder bleiben dabei und wie verändert sich ihr Rang?
# Overleaf caption: Länder aus Grafik 2 und Erstplatzierte aus allen Varianten · Rang je Richtung · Strich bedeutet ausgeschlossen
plot <- ggplot(rankDisplay, aes(scenario_label, country_label, label = rank_label)) +
  geom_text() +
  facet_grid(direction ~ ., scales = "free_y", space = "free_y") +
  scale_x_discrete(position = "top") +
  labs(x = NULL, y = NULL)
saveFigureWithData(plot, rankDisplay, "04b_laender_je_auswahlregel", width = 23, height = 15)

# Show the three largest increases under either measure, on the same eligible countries.
positiveChanges <- baseline[change_pp > 0 & !is.na(relative_change_pct)]
relativeCountries <- unique(c(
  head(positiveChanges[order(-change_pp, country_code), country_code], 3L),
  head(positiveChanges[order(-relative_change_pct, country_code), country_code], 3L)
))
relativeData <- ranking[scenario == "baseline" & country_code %in% relativeCountries &
                         metric %in% c("change_pp", "relative_change_pct") & !is.na(value)]
startLabel <- scales::label_number(accuracy = 0.01, decimal.mark = ",", suffix = " %")
relativeData[, country_label := sprintf("%s (Start: %s)", country_name,
                                       fifelse(start_pct < 0.01, "< 0,01 %", startLabel(start_pct)))]
relativeOrder <- relativeData[metric == "change_pp"][order(value, country_code), country_label]
relativeData[, country_label := factor(country_label, levels = relativeOrder)]
relativeData[, metric_label := factor(metric, levels = c("change_pp", "relative_change_pct"),
                                       labels = c("Prozentpunkte", "Relativ zum Start (%)"))]
# Overleaf title: Welcher Anstieg ist in Prozentpunkten und relativ am größten?
# Overleaf caption: Dieselben Länder in beiden Feldern · Anfangsquote beim Land
plot <- ggplot(relativeData, aes(value, country_label)) +
  geom_col() +
  facet_wrap(~ metric_label, scales = "free_x") +
  labs(x = NULL, y = NULL)
saveFigureWithData(plot, relativeData, "05_absolut_und_relativ", width = 23, height = 12)

# Keep the focus on whether a different country leads when comparing declines per year.
timeMetrics <- ranking[scenario == "baseline" & metric %in% c("change_pp", "annual_change_pp")]
illustrated <- unique(c(
  head(timeMetrics[metric == "change_pp" & value < 0][order(value, country_code), country_code], 3L),
  head(timeMetrics[metric == "annual_change_pp" & value < 0][order(value, country_code), country_code], 3L)
))
timeData <- timeMetrics[country_code %in% illustrated]
timeData[, country_label := sprintf("%s (%d J.)", country_name, years_elapsed)]
countryOrder <- timeData[metric == "change_pp"][order(-value, country_code), country_label]
timeData[, country_label := factor(country_label, levels = countryOrder)]
timeData[, metric_label := factor(metric, levels = c("change_pp", "annual_change_pp"),
                                   labels = c("Gesamt (Prozentpunkte)", "Pro Jahr (Prozentpunkte)"))]
# Overleaf title: Wo ist der Rückgang insgesamt und pro Jahr am stärksten?
# Overleaf caption: Dieselben Länder in beiden Feldern · Intervalllänge beim Land
plot <- ggplot(timeData, aes(value, country_label)) +
  geom_col() +
  facet_wrap(~ metric_label, scales = "free_x") +
  labs(x = NULL, y = NULL)
saveFigureWithData(plot, timeData, "06_insgesamt_und_pro_jahr", width = 23, height = 12)
