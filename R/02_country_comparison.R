# Selection is independent of the size and direction of the poverty change.
nearestYear <- function(years, target, tolerance) {
  eligible <- years[abs(years - target) <= tolerance]
  eligible[order(abs(eligible - target), eligible)][1L]
}

assessSeries <- function(series, tolerance, minimumSurveys, targetStart, targetEnd, minimumYears) {
  validYears <- series[!is.na(headcount), year]
  startYear <- nearestYear(validYears, targetStart, tolerance)
  endYear <- nearestYear(validYears, targetEnd, tolerance)
  interval <- series[year >= startYear & year <= endYear]
  startIndex <- match(startYear, series$year)
  endIndex <- match(endYear, series$year)
  duration <- endYear - startYear
  nSurveys <- sum(!is.na(interval$headcount))
  flags <- unique(interval$survey_comparability)
  reason <- fcase(
    is.na(startYear) & is.na(endYear), "missing_both_windows",
    is.na(startYear), "missing_start_window",
    is.na(endYear), "missing_end_window",
    duration < minimumYears, "interval_too_short",
    nSurveys < minimumSurveys, "too_few_surveys",
    anyNA(flags), "missing_comparability",
    length(flags) != 1L, "comparability_break",
    default = "eligible"
  )

  data.table(
    country_name = series$country_name[1L],
    region_name = series$region_name[1L],
    start_year = startYear, end_year = endYear, years_elapsed = duration,
    start_pct = 100 * series$headcount[startIndex],
    end_pct = 100 * series$headcount[endIndex],
    start_survey_year = series$survey_year[startIndex],
    end_survey_year = series$survey_year[endIndex],
    start_survey_acronym = series$survey_acronym[startIndex],
    end_survey_acronym = series$survey_acronym[endIndex],
    reporting_years = paste(interval[!is.na(headcount), sort(year)], collapse = ";"),
    comparability_codes = paste(sort(flags, na.last = TRUE), collapse = ";"),
    n_surveys = nSurveys,
    distance_to_targets = abs(startYear - targetStart) + abs(endYear - targetEnd),
    owid_endpoints = sum(series$owid_selected[c(startIndex, endIndex)], na.rm = TRUE),
    first_check = reason
  )
}

compareCountries <- function(surveys, scenarios, targetStart = 2010L, targetEnd = 2020L,
                             minimumYears = 8L) {
  candidates <- rbindlist(lapply(seq_len(nrow(scenarios)), function(i) {
    scenario <- scenarios[i]
    assessed <- surveys[, assessSeries(.SD, scenario$tolerance, scenario$minimum_surveys,
                                        targetStart, targetEnd, minimumYears),
                        by = .(country_code, welfare_type)]
    assessed[, scenario := scenario$id]
    assessed
  }))
  eligible <- candidates[first_check == "eligible"]
  setorder(eligible, scenario, country_code, distance_to_targets, -n_surveys,
           -owid_endpoints, welfare_type)
  eligible[, selection_rank := seq_len(.N), by = .(scenario, country_code)]
  candidates[eligible, on = .(scenario, country_code, welfare_type),
             selection_rank := i.selection_rank]
  candidates[, decision := first_check]
  candidates[selection_rank == 1L, decision := "included"]
  candidates[selection_rank > 1L, decision := "eligible_alternative"]
  setorder(candidates, scenario, country_code, welfare_type)
  candidates
}
