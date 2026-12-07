source("R/00_setup.R", local = TRUE, encoding = "UTF-8")
aggregates <- readRDS("data_clean/aggregates.rds")
thresholdLabels <- c(pct_below_3 = "3 Dollar", pct_below_4_20 = "4,20 Dollar",
                     pct_below_8_30 = "8,30 Dollar")
world <- aggregates[type == "world" & year %between% c(1990L, 2024L)]
stopifnot(nrow(world) == 35L, identical(sort(world$year), 1990:2024),
          !any(world$is_projection), !anyNA(world[, names(thresholdLabels), with = FALSE]),
          all(world$pct_below_3 <= world$pct_below_4_20),
          all(world$pct_below_4_20 <= world$pct_below_8_30))
worldThresholds <- melt(world, id.vars = c("region_name", "year", "is_projection"),
                        measure.vars = names(thresholdLabels), variable.name = "threshold_field",
                        value.name = "poverty_pct")
worldThresholds[, threshold_label := factor(thresholdLabels[as.character(threshold_field)],
                                           levels = thresholdLabels)]
thresholdYears <- worldThresholds[year %in% c(1990L, 2000L, 2010L, 2020L, 2024L)]
writeCheck(thresholdYears, "world_threshold_reference_years")

plot <- ggplot(worldThresholds, aes(year, poverty_pct, colour = threshold_label)) +
  geom_line() +
  expand_limits(y = 0) +
  labs(title = "Weltweite Armutsquoten bei drei Armutsgrenzen", x = "Jahr",
       y = "Armutsquote (%)", colour = "Grenze pro Tag",
       caption = "Modellierte Weltreihe · internationale Dollar in Kaufkraft von 2021")
saveFigureWithData(plot, worldThresholds, "09_alternative_armutsgrenzen", width = 20, height = 12)
