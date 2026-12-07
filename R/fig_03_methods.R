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
stopifnot(sum(coverage$countries) == nrow(catalog),
          all(abs(coverage[, sum(share_pct), by = region_name]$V1 - 100) < 1e-8))
writeCheck(coverage, "survey_method_coverage_regions")

# Restore the seven-region composition from 32e5fb3 using the current course data.
regionalMethods <- copy(coverage)
regionOrder <- unique(surveys[, .(region_code, region_name)])[order(region_code), region_name]
regionalMethods[, region := factor(region_name, levels = rev(regionOrder))]
regionalMethods[, method := factor(method_category, levels = methodLevels)]
regionalMethods[, share_label := fifelse(share_pct >= 7, labelPct(round(share_pct)), "")]
regionalMethods[, label_colour := fifelse(method_category == "Keine Erhebung im Zeitfenster",
                                          "#283545", "white")]
regionAxis <- regionalMethods[, .(n = first(region_total)), by = region_name]
regionAxis[, axis_name := sprintf("%s\n(n = %d Länder)", regionLabels[region_name], n)]
methodColours <- setNames(c("#315F87", "#A0523A", "#77764C", "#D9DEE3"), methodLevels)

# Overleaf title: Erhebungsarten nach Weltbankregion
# Overleaf caption: Jüngstes nationales Erhebungsjahr je Land innerhalb von 2015–2024 · Länder zählen einmal
plot <- ggplot(regionalMethods, aes(region, share_pct, fill = method, group = method)) +
  geom_col(width = 0.65, position = position_stack(reverse = TRUE)) +
  geom_text(aes(label = share_label, colour = label_colour),
            position = position_stack(vjust = 0.5, reverse = TRUE), size = 3.5) +
  scale_colour_identity() +
  scale_fill_manual(values = methodColours, drop = FALSE) +
  scale_x_discrete(labels = setNames(regionAxis$axis_name, regionAxis$region_name)) +
  scale_y_continuous(limits = c(0, 100), breaks = seq(0, 100, 25),
                     labels = labelPct, expand = expansion(mult = c(0, 0.035)),
                     oob = scales::squish) +
  coord_flip() +
  guides(fill = guide_legend(nrow = 1)) +
  labs(x = NULL, y = "Anteil der Länder im Kursdatensatz", fill = NULL)
coverageTheme <- theme_minimal(base_size = 12) +
  theme(panel.grid = element_blank(), legend.position = "bottom")
saveFigureWithData(plot, regionalMethods, "07a_regionale_erhebungsarten",
                   width = 25, height = 14, plotTheme = coverageTheme)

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

# Use the same country-year pairs as figure 8. Count each matched country once.
pairCountries <- unique(pairData[, .(country_code, region_name)])
stopifnot(!anyDuplicated(pairCountries$country_code))
pairCountries[, has_pair := country_code %in% pairs$country_code]
writeCheck(pairCountries, "survey_pair_coverage_countries")
pairCoverage <- pairCountries[, .(available_countries = .N, paired_countries = sum(has_pair)),
                               by = region_name]
setorder(pairCoverage, paired_countries, region_name)
pairCoverage[, region_label := gsub("\n", " ", regionLabels[region_name])]
pairCoverage[, region_label := factor(region_label, levels = region_label)]
stopifnot(sum(pairCoverage$paired_countries) == uniqueN(pairs$country_code))
# Overleaf title: Aus welchen Regionen stammen die Länder im Methodenvergleich?
# Overleaf caption: Länder mit mindestens einem Einkommens- und Konsumwert im selben Berichtsjahr von 1990 bis 2024
plot <- ggplot(pairCoverage, aes(paired_countries, region_label)) +
  geom_col() +
  geom_text(aes(label = paired_countries), hjust = 0, nudge_x = 0.2) +
  scale_x_continuous(breaks = scales::breaks_width(5), expand = expansion(mult = c(0, 0.13))) +
  labs(x = "Länder mit mindestens einem Paar", y = NULL)
saveFigureWithData(plot, pairCoverage, "07_erhebungsarten", width = 20, height = 11)


countryMedians <- pairs[, .(n_pairs = .N, median_pp = median(difference_pp)),
                       by = .(country_code, country_name_income)]
setorder(countryMedians, median_pp, country_code)
countryMedians[, country_label := factor(country_name_income, levels = country_name_income)]
writeCheck(pairs, "survey_method_pairs")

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

pairPlotData <- merge(pairs, countryMedians[, .(country_code, country_label, n_pairs, median_pp)],
                      by = "country_code")
# Overleaf title: Wie unterscheiden sich Einkommens- und Konsumquoten innerhalb eines Landes?
# Overleaf caption: Transparente Punkte sind Länder-Jahr-Paare · schwarze Rauten zeigen den Ländermedian
# Jitter only within a country's row to reveal overlaps; x stays at the exact difference in percentage points.
plot <- ggplot(pairPlotData, aes(difference_pp, country_label)) +
  geom_vline(xintercept = 0) +
  geom_point(alpha = 0.3, position = position_jitter(width = 0, height = 0.20, seed = 1L)) +
  geom_point(data = countryMedians, aes(x = median_pp), shape = 18, size = 2.8, colour = "black") +
  labs(x = "Einkommensquote minus Konsumquote (Prozentpunkte)", y = NULL)
saveFigureWithData(plot, pairPlotData, "08_einkommen_und_konsum", width = 23, height = 17)
