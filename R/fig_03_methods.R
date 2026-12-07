source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
surveys <- readRDS("data_clean/surveys.rds")

# The denominator is all countries with national PIP rows, including those without a recent survey.
catalog <- unique(surveys[, .(country_code, country_name, region_name)])
stopifnot(!anyDuplicated(catalog$country_code))
latest <- surveys[year %between% c(2015L, 2024L) & welfare_type %in% names(welfareLabels),
                  .(welfare_type = welfare_type[year == max(year)], year = max(year)),
                  by = country_code]
latestTypes <- latest[, .(latest_year = first(year), n_methods = uniqueN(welfare_type),
  method_category = if (uniqueN(welfare_type) == 2L) "Beide" else welfareLabels[first(welfare_type)]),
  by = country_code]
coverageCountries <- merge(catalog, latestTypes, by = "country_code", all.x = TRUE)
coverageCountries[is.na(latest_year), method_category := "Keine Erhebung im Zeitfenster"]
writeCheck(coverageCountries, "survey_method_coverage_countries")

methodLevels <- c("Einkommen", "Konsum", "Beide", "Keine Erhebung im Zeitfenster")
coverage <- coverageCountries[, .(countries = .N), by = .(region_name, method_category)]
coverage <- merge(CJ(region_name = sort(unique(catalog$region_name)), method_category = methodLevels),
                  coverage, by = c("region_name", "method_category"), all.x = TRUE)
coverage[is.na(countries), countries := 0L]
coverage[, region_total := sum(countries), by = region_name]
coverage[, share_pct := 100 * countries / region_total]
coverage[, region_label := sprintf("%s (n = %d)", gsub("\n", " ", regionLabels[region_name]),
                                   region_total)]
coverage[, method_label := factor(method_category, levels = methodLevels)]
stopifnot(sum(coverage$countries) == nrow(catalog),
          all(abs(coverage[, sum(share_pct), by = region_name]$V1 - 100) < 1e-8))
plot <- ggplot(coverage, aes(share_pct, region_label, fill = method_label)) +
  geom_col() +
  labs(title = "Erhebungsarten im jüngsten verfügbaren Berichtsjahr",
       x = "Anteil der Länder (%)", y = NULL, fill = NULL,
       caption = "Nationale Erhebungen von 2015–2024 · Länder des Kursdatensatzes")
saveFigureWithData(plot, coverage, "07_erhebungsarten", width = 25, height = 13)

pairData <- surveys[year %between% c(1990L, 2024L) & !is.na(headcount) &
                      welfare_type %in% names(welfareLabels),
  .(country_code, country_name, region_name, year, welfare_type, survey_acronym,
    survey_year, survey_coverage, survey_comparability, owid_selected, poverty_pct = 100 * headcount)]
pairs <- merge(pairData[welfare_type == "income"], pairData[welfare_type == "consumption"],
               by = c("country_code", "year"), suffixes = c("_income", "_consumption"))
stopifnot(!anyDuplicated(pairs, by = c("country_code", "year")),
          all(pairs$country_name_income == pairs$country_name_consumption))
pairs[, difference_pp := poverty_pct_income - poverty_pct_consumption]
pairs[, same_acronym := !is.na(survey_acronym_income) & !is.na(survey_acronym_consumption) &
        nzchar(survey_acronym_income) & survey_acronym_income == survey_acronym_consumption]
pairs[, same_survey_year := !is.na(survey_year_income) & !is.na(survey_year_consumption) &
        survey_year_income == survey_year_consumption]
pairs[, same_coverage := !is.na(survey_coverage_income) & !is.na(survey_coverage_consumption) &
        nzchar(survey_coverage_income) & survey_coverage_income == survey_coverage_consumption]
pairs[, metadata_match := same_acronym & same_survey_year & same_coverage]

countryMedians <- pairs[, .(n_pairs = .N, median_pp = median(difference_pp)),
                       by = .(country_code, country_name_income)]
setorder(countryMedians, median_pp, country_code)
countryMedians[, country_label := sprintf("%s (n = %d)", country_name_income, n_pairs)]
countryMedians[, country_label := factor(country_label, levels = country_label)]
pairs[countryMedians, on = "country_code", country_label := i.country_label]
pairs <- merge(pairs, countryMedians[, .(country_code, n_pairs, median_pp)], by = "country_code")

# Keep the raw pair years for the sensitivity comparison with and without matching metadata.
matchedCountries <- pairs[metadata_match == TRUE, unique(country_code)]
pairGroups <- rbindlist(list(
  pairs[, .(subset = "all_pairs", country_code, difference_pp)],
  pairs[country_code %in% matchedCountries,
        .(subset = "all_pairs_in_metadata_countries", country_code, difference_pp)],
  pairs[metadata_match == TRUE, .(subset = "matching_metadata", country_code, difference_pp)]
))
writeCheck(pairGroups[, .(n_pairs = .N, median_pp = median(difference_pp)),
                      by = .(subset, country_code)], "survey_method_metadata_sensitivity")

plot <- ggplot(pairs, aes(difference_pp, country_label)) +
  geom_vline(xintercept = 0) +
  geom_point() +
  geom_point(data = countryMedians, aes(x = median_pp), shape = 18, size = 3) +
  labs(title = "Einkommensquote minus Konsumquote", x = "Differenz (Prozentpunkte)", y = NULL,
       caption = "Punkte: Länder-Jahr-Paare · Rauten: Median je Land · Berichtsjahre 1990–2024")
saveFigureWithData(plot, pairs, "08_einkommen_und_konsum", width = 22, height = 19)
