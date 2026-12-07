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

# Use the largest absolute countertrend, with country code as a stable tie breaker.
counterCases <- baseline[countertrend == TRUE][order(-abs(change_pp), country_code)]
counterCode <- head(counterCases$country_code, 1L)
mainCases <- ranking[scenario == "baseline" & metric == "change_pp" &
                       ((value < 0 & rank_decline == 1) | (value > 0 & rank_increase == 1))]
baseline[, label := fifelse(country_code %in% c(mainCases$country_code, counterCode),
                           sprintf("%s (%d–%d)", country_name, start_year, end_year), "")]
plotLimit <- max(baseline$start_pct, baseline$end_pct, 1)
plot <- ggplot(baseline, aes(start_pct, end_pct, colour = region_name)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed") +
  geom_point() +
  geom_text(data = baseline[nzchar(label)], aes(label = label), vjust = -0.5,
            check_overlap = TRUE, show.legend = FALSE) +
  coord_equal(xlim = c(0, plotLimit), ylim = c(0, plotLimit)) +
  scale_colour_discrete(labels = regionLabels) +
  labs(title = "Armutsquote am Anfang und Ende des Länderintervalls",
       x = "Anfangsquote (%)", y = "Endquote (%)", colour = "Weltbankregion",
       caption = sprintf("Nationale Erhebungen um %d und %d · %d Länder · ±2 Jahre, min. 3 Erhebungen",
                         targetStart, targetEnd, nrow(baseline)))
saveFigureWithData(plot, baseline, "02_laendervergleich", width = 24, height = 16)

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

caseTitle <- if (nrow(case)) sprintf("%s und %s", case$country_name, regionLabels[case$region_name]) else
  "Kein Land mit einem Gegenlauf im Basisfall"
plot <- ggplot(caseData, aes(year, poverty_pct, colour = series)) +
  geom_line(data = caseData[series == "Modellierte Regionalquote"]) +
  geom_point(data = caseData[series == "Nationale Erhebung"]) +
  expand_limits(y = 0) +
  scale_x_continuous(breaks = sort(unique(caseData$year))) +
  labs(title = gsub("\n", " ", caseTitle, fixed = TRUE), x = "Jahr", y = "Armutsquote (%)",
       colour = NULL, caption = "Nationales Land und Weltbankregion im selben tatsächlichen Intervall")
saveFigureWithData(plot, caseData, "03_regionaler_gegenlauf", width = 22, height = 12)

coverage <- selected[, .(countries = .N), by = .(scenario,
  region_group = fifelse(region_name == "Sub-Saharan Africa", "Subsahara-Afrika", "Übrige Regionen"))]
coverage <- merge(CJ(scenario = scenarios$id, region_group = c("Subsahara-Afrika", "Übrige Regionen")),
                  coverage, by = c("scenario", "region_group"), all.x = TRUE)
coverage[is.na(countries), countries := 0L]
coverage[, scenario_label := factor(scenarios$label[match(scenario, scenarios$id)],
                                    levels = rev(scenarios$label))]
coverage[, total_countries := sum(countries), by = scenario]
plot <- ggplot(coverage, aes(countries, scenario_label, fill = region_group)) +
  geom_col() +
  geom_text(data = coverage[region_group == "Übrige Regionen"],
            aes(x = total_countries, label = total_countries), hjust = -0.25) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.1))) +
  labs(title = "Länderabdeckung nach Auswahlregel", x = "Anzahl Länder", y = NULL, fill = NULL)
saveFigureWithData(plot, coverage, "04_laenderauswahl_sensitivitaet", width = 22, height = 12)

relativeData <- baseline[!is.na(relative_change_pct)]
relativeData[, start_group := fifelse(start_pct < 1, "Unter 1 %", "Ab 1 %")]
plot <- ggplot(relativeData, aes(change_pp, relative_change_pct, shape = start_group)) +
  geom_hline(yintercept = 0) +
  geom_vline(xintercept = 0) +
  geom_point() +
  labs(title = "Änderung in Prozentpunkten und relativ zur Anfangsquote",
       x = "Gesamtänderung (Prozentpunkte)", y = "Relative Änderung (%)",
       shape = "Anfangsquote", caption = "Länder mit Anfangsquote 0 % bleiben im Prozentpunktvergleich.")
saveFigureWithData(plot, relativeData, "05_absolut_und_relativ", width = 22, height = 13)

# Illustrative cases are the two strongest falls and rises in either of the two measures.
timeMetrics <- ranking[scenario == "baseline" & metric %in% c("change_pp", "annual_change_pp")]
illustrated <- unique(timeMetrics[(value < 0 & rank_decline <= 2L) |
                                   (value > 0 & rank_increase <= 2L), country_code])
timeData <- timeMetrics[country_code %in% illustrated]
timeData[, country_label := sprintf("%s (%d J.)", country_name, years_elapsed)]
countryOrder <- timeData[metric == "change_pp"][order(-value, country_code), country_label]
timeData[, country_label := factor(country_label, levels = countryOrder)]
timeData[, metric_label := factor(metric, levels = c("change_pp", "annual_change_pp"),
                                   labels = c("Gesamt (Prozentpunkte)", "Pro Jahr (Prozentpunkte)"))]
plot <- ggplot(timeData, aes(value, country_label)) +
  geom_vline(xintercept = 0) +
  geom_point() +
  facet_wrap(~ metric_label, scales = "free_x") +
  labs(title = "Gesamtänderung und durchschnittliche Änderung pro Jahr",
       x = "Änderung der Armutsquote", y = NULL,
       caption = "Dieselben Länder in beiden Feldern · tatsächliche Intervalllänge beim Land")
saveFigureWithData(plot, timeData, "06_insgesamt_und_pro_jahr", width = 23, height = 13)
