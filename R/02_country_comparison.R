# Find continuous spells within each country and welfare measure.
comparableSurveys <- function(surveys, firstYear, lastYear) {
  observations <- surveys[year %between% c(firstYear, lastYear)]
  setorder(observations, country_code, welfare_type, year)
  observations[, spell_id := rleid(survey_comparability), by = .(country_code, welfare_type)]
  observations[!is.na(survey_comparability) & !is.na(headcount)]
}

# Enumerate every pair of actual reporting years within a single comparable spell.
surveyIntervals <- function(observations) {
  observations[, if (.N >= 2L) {
    endpoints <- utils::combn(.N, 2L)
    start <- endpoints[1L, ]
    end <- endpoints[2L, ]
    .(start_year = year[start], end_year = year[end], years_elapsed = year[end] - year[start],
      start_pct = 100 * headcount[start], end_pct = 100 * headcount[end],
      start_survey_year = survey_year[start], end_survey_year = survey_year[end],
      start_survey_acronym = survey_acronym[start], end_survey_acronym = survey_acronym[end],
      n_surveys = end - start + 1L,
      owid_endpoints = as.integer(owid_selected[start]) + as.integer(owid_selected[end]))
  }, by = .(country_code, country_name, region_name, welfare_type, spell_id, survey_comparability)]
}

# Rank periods by regional coverage, then country coverage, then duration. Earlier starts break ties.
comparePeriods <- function(intervals) {
  periods <- intervals[, .(regions = uniqueN(region_name), countries = uniqueN(country_code)),
                       by = .(start_year, end_year, years_elapsed)]
  setorder(periods, -regions, -countries, -years_elapsed, start_year)
  periods[, selected := seq_len(.N) == 1L]
  periods
}

selectCommonSeries <- function(intervals, period) {
  common <- intervals[start_year == period$start_year & end_year == period$end_year]
  setorder(common, country_code, -n_surveys, -owid_endpoints, welfare_type, spell_id)
  common[!duplicated(country_code)]
}

selectLongestSeries <- function(intervals) {
  longest <- copy(intervals)
  setorder(longest, country_code, -years_elapsed, -n_surveys,
           -owid_endpoints, start_year, welfare_type, spell_id)
  longest[!duplicated(country_code)]
}
