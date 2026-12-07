source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
aggregates <- readRDS("data_clean/aggregates.rds")
worldAndRegions <- aggregates[type %in% c("world", "region") & year %between% c(1990L, 2024L),
                              .(region_name, region_code, type, year, is_projection, pct_below_3)]
regionalTrends <- worldAndRegions[type == "region"]
stopifnot(nrow(regionalTrends) == 7L * 35L, uniqueN(regionalTrends$region_name) == 7L,
          nrow(worldAndRegions[type == "world"]) == 35L,
          !anyNA(worldAndRegions$pct_below_3), !any(worldAndRegions$is_projection))

endpointChanges <- worldAndRegions[order(year), .(start_year = first(year), end_year = last(year),
  start_pct = first(pct_below_3), end_pct = last(pct_below_3)), by = .(type, region_name, region_code)]
endpointChanges[, change_pp := end_pct - start_pct]
writeCheck(endpointChanges, "world_and_region_endpoints")

# Overleaf title: Extreme Armut nach Weltbankregion
# Overleaf caption: Modellierte Regionalreihen für die Grenze von 3 internationalen Dollar pro Tag (Kaufkraft von 2021)
plot <- ggplot(regionalTrends, aes(year, pct_below_3)) +
  geom_line() +
  expand_limits(y = 0) +
  facet_wrap(~ region_name, labeller = as_labeller(regionLabels), ncol = 3) +
  labs(x = "Jahr", y = "Armutsquote (%)")
saveFigureWithData(plot, regionalTrends, "01_regionale_verlaeufe", width = 24, height = 16)
