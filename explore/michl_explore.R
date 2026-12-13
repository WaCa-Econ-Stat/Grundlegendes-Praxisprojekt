# ---- Exploration (interactive, not part of run_all.R) ----
source("R/00_setup.R")

# surveys    <- fread("data_clean/surveys.rds")
# aggregates <- readRDS("data_clean/aggregates.rds")
# china      <- readRDS("data_clean/china.rds")

surveys    <- readRDS("data_clean/surveys.rds")
aggregates <- readRDS("data_clean/aggregates.rds")
china      <- readRDS("data_clean/china.rds")

# ---- Frequently used subsets ----
countries <- surveys[owid_selected == TRUE]   # one survey per country-year (OWID choice)
regions   <- aggregates[type == "region"]
world     <- aggregates[type == "world"]
# quick check------------------------------------------------#
#popsize <- fread("API_SP.POP.TOTL_DS2_en_csv_v2_257210.csv")
popSize <- read.csv("API_SP.POP.TOTL_DS2_en_csv_v2_257210.csv", skip = 4, check.names = FALSE)
popSize[popSize$`Country Code` == "WLD", c("1990", "2022")]
world[year == 1990, population_size := 5298962018]
world[year == 2022, population_size := 7988550201]
# bzw
world[year %in% c(1990, 2022), pct_below_3*population_size/100]
# addSize <- unique(regions[year %in% c(1990, 2022), .(region_name, year)])
# addSize$population_size <- c()
world[year %in% c(1990, 2022), .(round(pct_below_3*population_size/100/1e6), round(population_size/1e6),year, pct_below_3)]
#-------------------------------------------------------------#


# tweak:
# countries[country_name %in% c("Germany", "United States", "China", "Nigeria", "Ethiopia"), .(country_name, headcount, year)]
# countries[country_name %in% c("United States", "China", "Ethiopia") & (year == 1995 | year == 2015 | year == 2021), .(year, country_name, headcount, pct_below_3, poverty_gap, pct_below_8_30)]
# countries[country_name %in% c("United States", "China", "Ethiopia") & (year == 1995 | year == 2015 | year == 2021), .SD, .SDcols = patterns("^decile")]
# countries[country_name %in% c("United States", "China", "Ethiopia") & year %in% c(1995, 2015, 2021),
#           c(.(year, country_name, headcount, pct_below_3, poverty_gap, pct_below_8_30), mget(paste0("decile", 1:10)))]
# ggplot(countries[country_name %in% c("United States", "China", "Ethiopia") & year %in% c(1995, 2015, 2021)], 
#        aes(group = country_name), colour = "year")
# #mget(paste0("decile", (1:10)))
#  

# altes subset##########################################
stackdec <- countries[country_name %in% c("United States", "China", "Ethiopia") & year %in% c(1995, 2015, 2021),]
stackdec <- melt(stackdec, measure.vars = paste0("decile", 1:10), value.name = "share", variable.name = "decile",
                 id.vars = c("country_name", "year", "reporting_pop", "mean"))
stackdec[, decile := as.integer(sub("decile", "", decile))]
stackdec[, cy := paste(country_name, year)]
stackdec[, decile_gr := cut(decile, breaks = c(0, 1, 3, 6, 9, 10), labels = c("1", "2–3", "4–6", "7–9", "10"))]
#stackdec[5000:5050, .(decile, decile_gr)]

stackdec[, share_gr := sum(share), by = .(decile_gr, cy)][, sum(unique(share_gr)), by = .(cy)][]# last just to control
ggplot(stackdec[country_name == "United States"], aes(x = cy, y = share_gr, fill = decile_gr)) +
  geom_col(position = position_stack(reverse = TRUE))
stackdec[, .(share, share_gr)]
surveys[, unique(country_name), by = region_name]

# repräsnetatn pro region? prep/explore 
countries[, .(country_name = sort(unique(country_name))), by = region_name]
countries[, .SD[, max(countries$reporting_pop)], .SDcols = c("region_name")]
countries[, .SD[reporting_pop == max(reporting_pop)], by = region_name,
          .SDcols = c("country_name", "year", "reporting_pop")]
countries[year >= 1990 & country_name %in% c("Russia", "Pakistan", "Nigeria", "China", "India", "Brazil", "United States", "Germany", "France"), .N, by = c("country_name")]
countries[year >= 1990 & country_name %in% c("Russia", "Pakistan", "Nigeria", "China", "India", "Brazil", "Germany", "France"), unique(year), by = c("country_name")]
#"United States",
options(datatable.print.nrows = Inf)   
# c(1993, 2004, 2011, 2022)
# verfügbakreit in Affraika? ok,. nigeria passt bzgl datenquali und größe...
countries[region_name == "Sub-Saharan Africa", c("year", "country_name")][, .N, by =c("country_name")]
countries[region_name == "Sub-Saharan Africa", c("year", "country_name")][, .(reporting_pop), by =c("country_name")]
countries[region_name == "Sub-Saharan Africa",
          .(nSurveys = .N,
            jahre    = paste(range(year), collapse = "–"),
            maxPop   = max(reporting_pop, na.rm = TRUE)),
          by = country_name][order(-maxPop)]
##

countries[region_name == "Middle East, North Africa, Afghanistan & Pakistan",
          .(nSurveys = .N,
            jahre    = paste(range(year), collapse = "–"),
            maxPop   = max(reporting_pop, na.rm = TRUE)),
          by = country_name][order(-maxPop)]


# erstes/zweites prep stackdec ? fix...
stackdec <- melt(stackdec, measure.vars = paste0("decile", 1:10), value.name = "share", variable.name = "decile",
                 id.vars = c("country_name", "year", "reporting_pop", "mean"))
stackdec[, decile := as.integer(sub("decile", "", decile))]
stackdec[, cy := paste(country_name, year)]
stackdec[, decile_gr := cut(decile, breaks = c(0, 1, 3, 6, 9, 10), labels = c("1", "2–3", "4–6", "7–9", "10"))]
stackdec <- stackdec[country_name %in% c("United States", "Pakistan","Nigeria", "China", "India", "Brazil", "Germany")]
stackdec[year >= 1990, .(country_name, year)]


unique(countries[region_name == "Sub-Saharan Africa",country_name])
unique(countries$region_name)
#################################################   stackdec new:
selCountries <- c("United States", "Pakistan","Egypt" ,"Nigeria", "Ethiopia","China", "India", "Brazil", "Germany")
refYears     <- countries[country_name == "India" & year >= 1990, year]
# jeweils: Land × jedes Referenzjahr
grid <- CJ(country_name = selCountries, year = refYears)
# pro Land und Referenzjahr den nächstgelegenen Survey suchen
pick <- countries[grid, on = .(country_name, year), roll = "nearest", .(country_name, refYear = i.year, year = x.year)]
pick[, yearDist := abs(year - refYear)][]#ok

# eindeutige Auswahl, zu weit entfernte raus
sel <- unique(pick[yearDist <= 3, .(country_name, year)])
stackdec <- countries[sel, on = .(country_name, year)]
stackdec[, .(year, country_name, welfare_type, survey_comparability)]

# long + Dezilgruppen
stackdec <- melt(stackdec, measure.vars = paste0("decile", 1:10), value.name = "share", variable.name = "decile",
                 id.vars = c("country_name", "year", "reporting_pop", "mean", "welfare_type","survey_comparability", "child_mortality", "gini", "reporting_gdp"))
stackdec[, decile := as.integer(sub("decile", "", decile))]
stackdec[, cy := paste(country_name, year)]
stackdec[, decile_gr := cut(decile, breaks = c(0, 1, 3, 6, 9, 10), labels = c("1", "2–3", "4–6", "7–9", "10"))]
stackdec[, .N, by = cy][N != 10] # leer?
#options(datatable.print.nrows = Inf) 
head(stackdec[country_name == "China" & year == 1993, .(country_name, year, welfare_type, survey_comparability, decile, decile_gr, share, mean)]) # philip

stackdec[country_name %in%  c( "Nigeria", "Ethiopia"),.(country_name, year, welfare_type, survey_comparability)]

# START: Langweilig... aber ... sauber und ... philip 1
ggplot(stackdec, aes(x = factor(year), y = share, fill = decile_gr)) +
  geom_col(position = position_stack(reverse = TRUE)) +
  facet_wrap(~ country_name, scales = "free_x") +
  scale_fill_viridis_d() #+
  # labs(x = NULL, y = "Anteil am Einkommen/Konsum", fill = "Dezil")

# stackdec[year < 1995, decile_gr_baseline := share, by = .(country_name, decile_gr)]
# stackdec[, .(year, country_name, decile_gr, share, decile_gr_baseline)]
# stackdec[, decile_gr_baseline := unique(decile_gr_baseline)[1], by = .(country_name, decile_gr)]
# zusammenlegen von je 2-3 decilen via sum(share)...
grp <- stackdec[, .(share = sum(share)), by = .(country_name, year, decile_gr)]
grp[, base := share[which.min(year)], by = .(country_name, decile_gr)]
grp[, relChange := share / base]
grp[, ppChange := share - base]
# reine relative Position der gruppenmittel innerhalb des Landes....
ggplot(grp, aes(year, relChange, colour = decile_gr)) +
  geom_hline(yintercept = 1, linetype = "dashed") +
  geom_line() + geom_point(size = 1) +
  facet_wrap(~ country_name) +
  scale_colour_viridis_d()

# ggplot(grp, aes(year, ppChange, colour = decile_gr)) +
#   geom_hline(yintercept = 1, linetype = "dashed") +
#   geom_line() + geom_point(size = 1) +
#   facet_wrap(~ country_name) +
#   scale_colour_viridis_d()


# last <- grp[, .SD[year == max(year)], by = country_name][decile_gr %in% c("1", "4–6", "10")]
# grp[, label := paste0(country_name, " (", min(year), "–", max(year), ")"), by = country_name]
# last <- last[unique(grp[, .(country_name, label)]), on = "country_name", nomatch = 0]
# 
# ord <- last[decile_gr == "1"][order(ppChange), label]
# last[, label := factor(label, levels = ord)]
# par(mfcol = c(1, 2))
# p1 <- ggplot(last, aes(ppChange, label, colour = decile_gr)) +
#   geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
#   geom_line(aes(group = label), colour = "grey80") +
#   geom_point(size = 2) +
#   labs(y = NULL)
#   scale_colour_viridis_d() 
# 
# p2 <- ggplot(last, aes(relChange, label, colour = decile_gr)) +
#   geom_vline(xintercept = 1, linetype = "dashed", colour = "grey50") +
#   geom_line(aes(group = label), colour = "grey80") +
#   geom_point(size = 2) +
#   #scale_x_log10() +
#   labs(y = NULL) +
# theme(axis.text.y = element_blank(),
#   axis.ticks.y = element_blank())
# 
# library(patchwork)
# p1 + p2
###################
#### Vergleiche 4

grp <- stackdec[, .(share = sum(share), k = .N, meanInc = first(mean)),
                by = .(country_name, year, decile_gr)]
grp[, yGr := share * 10 * meanInc / k]                       # Pro-Kopf-Einkommen der Gruppe ($/Tag)
grp[, `:=`(base  = share[which.min(year)],
           yBase = yGr[which.min(year)]), by = .(country_name, decile_gr)]
grp[, `:=`(ppChange  = 100 * (share - base),                 # Anteil: Differenz in pp
           relChange = 100 * (share / base - 1),             # Anteil: rel. Differenz in %
           incChange = 100 * (yGr / yBase - 1),              # Einkommen: rel. Differenz in %
           absGain   = yGr - yBase)]                         # Einkommen: abs. Differenz $/Tag
grp[, label := paste0(country_name, " (", min(year), "–", max(year), ")"), by = country_name]

last <- grp[, .SD[year == max(year)], by = country_name][decile_gr %in% c("1", "4–6", "10")]
ord  <- last[decile_gr == "1"][order(ppChange), label]
last[, label := factor(label, levels = ord)]

noY <- theme(axis.text.y = element_blank(), axis.ticks.y = element_blank())

p1 <- ggplot(last, aes(ppChange, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Anteil Gesamteinkommen: pp diff", y = NULL)

p2 <- ggplot(last, aes(relChange, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Anteil Gesamteinkommen: rel diff (%)", y = NULL) + noY

p3 <- ggplot(last, aes(incChange, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Einkommen Gruppe: rel diff (%)", y = NULL) + noY

p4 <- ggplot(last, aes(absGain, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Einkommen Gruppe: abs diff ($/Tag)", y = NULL) + noY

library(patchwork)
p1 + p2 + p3 + p4 + plot_layout(nrow = 1, guides = "collect")
ggplot(last, aes(incChange, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Einkommen Gruppe: rel diff (%)", y = NULL)
ggplot(last, aes(absGain, label, colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  scale_colour_viridis_d() +
  labs(x = "Einkommen Gruppe: abs diff ($/Tag)", y = NULL) 


grp[country_name == "Germany"][year %in% range(year) & decile_gr %in% c("1", "4–6", "10"),
                               .(year, decile_gr, share, k, meanInc, yGr, yBase, absGain, incChange)][order(decile_gr, year)]
stackdec[country_name == "Germany" & year %in% c(1993, 2022), .(country_name, year, welfare_type, survey_comparability, decile, decile_gr, share, mean)]
###################
countries[country_name == "China", .(year, decile1)]

#old
ggplot(last, aes(relChange, reorder(label, relChange * (decile_gr == "1"), FUN = sum), colour = decile_gr)) +
  geom_vline(xintercept = 1, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
  #scale_x_log10() +
  labs(y = NULL)
# experiment:
grp <- stackdec[, .(share = sum(share), k = .N, meanInc = first(mean)),
                by = .(country_name, year, decile_gr)]
grp[, yGr := share * 10 * meanInc / k]       # mittleres Pro-Kopf-Einkommen in der Gruppe ($/Tag)

chg <- grp[decile_gr %in% c("1", "4–6", "10"),
           .(relChange = share[year == max(year)] / share[year == min(year)],
             absGain   = yGr[year == max(year)] - yGr[year == min(year)],
             relGain   = yGr[year == max(year)] / yGr[year == min(year)]),
           by = .(country_name, decile_gr)]

# wilder Philip
ggplot(chg[country_name %in% c("China", "Germany", "United States", "Nigeria")], aes(absGain, relChange, colour = decile_gr)) +
  geom_hline(yintercept = 1, linetype = "dashed") +
  geom_point() +
  geom_text(aes(label = country_name), size = 2.5, vjust = -0.8, show.legend = FALSE)

ggplot(chg, aes(absGain, relChange, colour = decile_gr)) +
  geom_hline(yintercept = 1, linetype = "dashed") +
  geom_point( size = 5) +
  #geom_text(aes(label = country_name), size = 2.5, vjust = -0.8, show.legend = FALSE) +
  facet_wrap(~ country_name)

#################################### GIC
gic <- stackdec[, .SD[year %in% range(year)], by = country_name]
gic[, yDec := share * 10 * mean] # mittlere Eink/dezil
gic[, label := paste0(country_name, " (", min(year), "–", max(year), ")"), by = country_name]
gic <- gic[, .(growth     = (yDec[year == max(year)] / yDec[year == min(year)])^(1 / (max(year) - min(year))) - 1,
               meanGrowth = (mean[year == max(year)] / mean[year == min(year)])^(1 / (max(year) - min(year))) - 1),
           by = .(country_name, label, decile)]


# GIC philip# rel jährliches wachstum des mittleren Einkommens in jedem Dezil
ggplot(gic, aes(decile, growth)) +
  geom_hline(yintercept = 0, colour = "grey60") +
  geom_hline(aes(yintercept = meanGrowth), linetype = "dashed") +
  geom_line() + geom_point(size = 1) +
  scale_x_continuous(breaks = 1:10) +
  facet_wrap(~ label)

ggplot(gic, aes(decile, growth, colour = country_name)) +
  geom_hline(yintercept = 0) + geom_line() + geom_point(size = 1) +
  scale_x_continuous(breaks = 1:10) +
  coord_flip()
#ne
# ggplot(gic, aes(growth, country_name)) +
#   geom_vline(xintercept = 0, colour = "grey60") +
#   geom_text(aes(label = decile, colour = decile), size = 2.5) +
#   geom_point(aes(x = meanGrowth), size = 3, shape = 21, fill = "black",
#              data = unique(gic[, .(country_name, meanGrowth)])) +
#   scale_colour_viridis_c(guide = "none")
#vll so:
gicMean <- unique(gic[, .(country_name, meanGrowth)])

ggplot(gic, aes(decile, growth, colour = country_name)) +
  geom_hline(yintercept = 0) +
  geom_hline(aes(yintercept = meanGrowth, colour = country_name),
             data = gicMean, linetype = "dashed", linewidth = 0.4) +
  geom_line() + geom_point(size = 1) +
  scale_x_continuous(breaks = 1:10) +
  coord_flip()
#### statt "radar plot".
#var1
# ends <- stackdec[, .SD[year %in% range(year)], by = country_name]
# ends[, yPart := share * mean]                 # Beitrag des Dezils zum Mittelwert ($/Tag); Summe = mean
# 
# ggplot(ends, aes(factor(year), yPart, fill = decile_gr)) +
#   geom_col(position = position_stack(reverse = TRUE)) +
#   facet_wrap(~ country_name, scales = "free_y") +
#   scale_fill_viridis_d()
#var2:
ends <- stackdec[, .SD[year %in% range(year)], by = country_name]
ends[, period := factor(fifelse(year == min(year), "t0", "t_last"), levels = c("t0", "t_last")), by = country_name]
ends[, label := paste0(country_name, " (", min(year), "–", max(year), ")"), by = country_name]
ends[, yPart := share * mean]
#ends[, yPart := yPart * 10 / .N, by = "decile_gr"]  # falsch
# WHAT IS stackdec für philip:
stackdec[country_name == "China", .(share, year, decile, mean, welfare_type, survey_comparability), key = "year"]

# "gestapelte Lorenzkurve" bzw 
ggplot(ends, aes(period, yPart, fill = decile_gr)) +
  geom_col(position = position_stack(reverse = TRUE)) +
  facet_wrap(~ label, scales = "free_y") +
  #geom_hline(aes(yintercept = mean), data = unique(ends[, .(label, period, mean)]), linetype = "dashed") +
    scale_fill_viridis_d()


# einkommen pro kopf & subgruppe:Philip
pc <- ends[, .(yPc = sum(share) * 10 * first(mean) / .N), by = .(label, period, decile_gr)] # period = t0/last
head(ends[country_name == "China", .(decile, decile_gr, year, share, mean, period)])
ggplot(pc, aes(decile_gr, yPc, fill = period)) +
  geom_col(position = "dodge") +
  facet_wrap(~ label, scales = "free_y")



# ggplot(last, aes(decile_gr, relChange, colour = decile_gr)) +
#   geom_vline(xintercept = 1, linetype = "dashed", colour = "grey50") +
#   geom_line(aes(group = label), colour = "grey80") +
#   geom_point(size = 2) +
#   #scale_x_log10() +
#   labs(y = NULL)
# RADAR:
r <- ends[, .(y = sum(share) * 10 * first(mean) / .N),       # .N = Anzahl Dezile in der Gruppe
          by = .(label, period, decile_gr)]
r[, pos := as.integer(decile_gr)]
r <- rbind(r, r[pos == 1][, pos := 6L])                     # Polygon schließen

ggplot(r, aes(pos, y, colour = period, group = period)) +
  geom_path() + geom_point(size = 1) +
  coord_polar() +
  scale_x_continuous(limits = c(1, 6), breaks = 1:5, labels = levels(ends$decile_gr)) +
  scale_y_continuous(limits = c(0, NA)) +
  facet_wrap(~ label, scales = "free_y")

inc <- ends[, .(y = sum(share) * 10 * first(mean) / .N), by = .(label, period, decile_gr)]
w   <- dcast(inc, label + decile_gr ~ period, value.var = "y")    # Spalten t0, t_last
w[, relGain := t_last / t0]
w[, `:=`(inner = t_last / max(t_last),
         outer = 1.2 + relGain / max(relGain)), by = label]
ref <- w[, .(refR = 1.2 + 1 / max(relGain)), by = label]           # Kreis für "kein Zuwachs"

rl <- melt(w, id.vars = c("label", "decile_gr"), measure.vars = c("inner", "outer"),
           variable.name = "ring", value.name = "r")
rl[, pos := as.integer(decile_gr)]
rl <- rbind(rl, rl[pos == 1][, pos := 6L])                          # Polygone schließen

ggplot(rl, aes(pos, r, colour = ring, group = ring)) +
  geom_hline(yintercept = 1.1, colour = "grey85") +                 # Trenner zwischen den Ringen
  geom_hline(aes(yintercept = refR), data = ref, linetype = "dashed", colour = "grey50") +
  geom_path() + geom_point(size = 1) +
  coord_polar() +
  scale_x_continuous(limits = c(1, 6), breaks = 1:5, labels = levels(ends$decile_gr)) +
  scale_y_continuous(limits = c(0, 2.2), breaks = NULL) +
  facet_wrap(~ label)
#
inc <- ends[, .(y = sum(share) * 10 * first(mean) / .N), by = .(label, period, decile_gr)]
w   <- dcast(inc, label + decile_gr ~ period, value.var = "y")        # Spalten t0, t_last
w   <- w[ends[period == "t0", .(mean0 = first(mean)), by = label], on = "label"]

w[, `:=`(Niveau_t0 = t0 / mean0,          # innen: × Landesmittel t0
         Zuwachs   = t_last / t0)]        # außen: Faktor
w[, label := paste0(label, "\nØ t0: ", round(mean0, 1), " $/Tag")]

rl <- melt(w, id.vars = c("label", "decile_gr"), measure.vars = c("Niveau_t0", "Zuwachs"),
           variable.name = "ring", value.name = "r")
rl[, pos := as.integer(decile_gr)]
rl <- rbind(rl, rl[pos == 1][, pos := 6L])

# philip, wild...
ggplot(rl, aes(pos, r, colour = ring, group = ring)) +
  geom_hline(yintercept = 1, linetype = "dashed", colour = "grey50") +
  geom_path() + geom_point(size = 1) +
  coord_polar() +
  scale_x_continuous(limits = c(1, 6), breaks = 1:5, labels = levels(ends$decile_gr)) +
  scale_y_continuous(limits = c(0, NA)) +
  facet_wrap(~ label)

############### alt ##############################################################################
last <- grp[, .SD[year == max(year)], by = country_name]#[decile_gr %in% c("1", "4–6", "10")]
grp[, label := paste0(country_name, " (", min(year), "–", max(year), ")"), by = country_name]
last <- last[unique(grp[, .(country_name, label)]), on = "country_name", nomatch = 0]
last[, sum(ppChange), by = c("country_name", y)]

ggplot(last, aes(ppChange, reorder(label, ppChange * (decile_gr == "1"), FUN = sum), colour = decile_gr)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_line(aes(group = label), colour = "grey80") +
  geom_point(size = 2) +
 # scale_x_log10() +
  labs(y = NULL)

summary(last$ppChange)

stackdec[decile == 1, .(survey_comparability, welfare_type), by = "country_name"]


ggplot(stackdec[decile_gr %in% c("1", "4-6", "10")], aes(x = year, y = share, fill = decile_gr)) +
  geom_line()
  facet_wrap(~ country_name, scales = "free_x") +
  scale_fill_viridis_d() 
       

stackdec <- melt(stackdec, measure.vars = paste0("decile", 1:10), value.name = "share", variable.name = "decile",
                 id.vars = c("country_name", "year", "reporting_pop", "mean", "welfare_type","survey_comparability", "child_mortality", "gini", "reporting_gdp"))
anyDuplicated(stackdec[country_name == "Nigeria", ])
x <- countries[country_name == "Nigeria" & year == 2010]
names(x)[sapply(x, uniqueN) > 1]
anyDuplicated(countries)
anyDuplicated(stackdec)

stackdec[, decile := as.integer(sub("decile", "", decile))]
stackdec[, cy := paste(country_name, year)]
stackdec[, decile_gr := cut(decile, breaks = c(0, 1, 3, 6, 9, 10), labels = c("1", "2–3", "4–6", "7–9", "10"))]
stackdec[, .N, by = cy][N != 10]

ggplot(stackdec, aes(x = year, y = decile, fill = decile_gr)) +
  geom_col(position = position_stack(reverse = TRUE)) +

stackdec <- countries[pick, ]
stackdec <- melt(stackdec, measure.vars = paste0("decile", 1:10), value.name = "share", variable.name = "decile",
                 id.vars = c("country_name", "year", "reporting_pop", "mean"))
stackdec[, decile := as.integer(sub("decile", "", decile))]
stackdec[, cy := paste(country_name, year)]
stackdec[, decile_gr := cut(decile, breaks = c(0, 1, 3, 6, 9, 10), labels = c("1", "2–3", "4–6", "7–9", "10"))]
#stackdec[5000:5050, .(decile, decile_gr)]

grp <- stackdec[, .(share_gr = sum(share)), by = .(cy, decile_gr)]
grp[, sum(share_gr), by = cy] # control... ok

ggplot(grp, aes(x = cy, y = share_gr, fill = decile_gr)) +
  geom_col(position = position_stack(reverse = TRUE))
ggplot(stackdec, aes(x = cy, y = share_per_decile, fill = decile)) +
  geom_col(position = position_stack(reverse = TRUE))

ggplot(stackdec, aes(x = year, y = share_per_decile, fill = decile)) +
  geom_col(position = position_stack(reverse = TRUE)) +
  facet_wrap(.~country_name)
######ALT pro region einkommensverteilung via decile....

# decCols <- paste0("decile", 1:10)

# stackdec <- countries[year %in% c(1995, 2015, 2021) & !is.na(decile1)]
# 
# stackdec <- melt(stackdec, measure.vars = decCols, variable.name = "decile", value.name = "share",
#                  id.vars = c("country_name", "region_name", "year", "reporting_pop", "mean"))
# 
# regDec <- stackdec[, .(gleich    = sum(share) / .N,
#                        bevoelk   = sum(share * reporting_pop) / sum(reporting_pop),
#                        einkommen = sum(share * reporting_pop * mean) / sum(reporting_pop * mean),
#                        nLaender  = .N),
#                    by = .(region_name, year, decile)]
# 
# regDec[decile == "decile1", .(region_name, year, nLaender)]   # wie viele Länder stecken je Balken drin?
# 
# regDec <- melt(regDec, id.vars = c("region_name", "year", "decile", "nLaender"),
#                variable.name = "weight", value.name = "share")
# 
# ggplot(regDec, aes(x = factor(year), y = share, fill = decile)) +
#   geom_col(position = position_stack(reverse = TRUE)) +
#   facet_grid(weight ~ region_name, labeller = labeller(region_name = regionLabels)) +
#   scale_fill_viridis_d() +
#   labs(x = NULL, y = "Anteil am Einkommen/Konsum", fill = NULL)

###


ggplot(regions, aes(x = median, y = mean))
ggplot(countries, aes(x = median, y = mean, colour = year)) +
  geom_abline(intercept = 0, slope = 1, linetype = "dashed", colour = "grey50") +
  geom_point(size = 1, alpha = 0.6) +
  scale_x_log10() + scale_y_log10() +
  labs(x = "Median ($/Tag)", y = "Mittelwert ($/Tag)", colour = NULL)
#
ggplot(countries[year == 2015], aes(x = median, y = mean, colour = year)) +
  geom_abline(intercept = 0, slope = 1, linetype = "dashed") +   #"grey50"
  geom_point(size = 1, alpha = 0.6) +
  labs(x = "Median ($/Tag)", y = "Mittelwert ($/Tag)") + 
  facet_wrap(~ region_name) #labeller = as_labeller(regionLabels)

countries[, .SD[which.max(year)], by = "country_name"][, range(year)]
just.once <- countries[, .(.N, reporting_pop), by = "country_name"][N == 1, .(country.name)] # ok die lassen wir weg
countries[, .SD[!.N <= 1, ], by = "country_name"][, .SD[year == min(year) | year == max(year)], by = "country_name"]
# two <- countries[, .SD[!.N <= 1, ], by = "country_name"][, .SD[year == min(year) | year == max(year)], by = "country_name"][
#   ,.SD[year == min(year),], by = "country_name"][,.SD[year == max(year), year2 := "last"], by = "country_name"]
two <- countries[, if (.N > 1) .SD, by = country_name][, .SD[year %in% range(year)], by = country_name][
    , period := fifelse(year == min(year), "first", "last"), by = country_name][]

#countries[countries[, .I[which.max(year)], by = country_name]$V1]
# neeee:
ggplot(two, aes(x = headcount, y = gini, colour = period)) +
  #geom_abline(intercept = 0, slope = 1, linetype = "dashed") +   #"grey50"
  geom_point(size = 1, alpha = 0.6) +
 # labs(x = "Median ($/Tag)", y = "Mittelwert ($/Tag)") + 
  facet_wrap(~ region_name) #labeller = as_labeller(regionLabels)
ggplot(two, aes(x = headcount, y = gini, colour = period)) +
  geom_point(size = 1, alpha = 0.6) +
  geom_smooth(method = "lm", formula = y ~ x, linewidth = 0.6) +
  facet_wrap(~ region_name)

  decLong <- melt(dt, id.vars = c("country_code", "year"),
                            measure.vars = paste0("decile", 1:10),
                            variable.name = "decile", value.name = "share")
decLong[, cy := paste(country_code, year)]


# long format over all poverty lines, e.g. for regions
regionsLong <- melt(regions, id.vars = c("region_name", "year", "is_projection"),
                    measure.vars = names(povertyLines), variable.name = "line", value.name = "pct")
regionsLong[, line_usd := povertyLines[as.character(line)]]

# ---- Example: country series (grey) + regional estimate, one panel per region ----
p <- ggplot(countries[year >= 1990], aes(year, pct_below_3)) +
  geom_line(aes(group = country_code), colour = "grey75", linewidth = 0.3) +
  geom_line(data = regions[year >= 1990 & is_projection == FALSE], linewidth = 0.8) +
  facet_wrap(~ region_name, ncol = 4, labeller = as_labeller(regionLabels)) +
  scale_x_continuous(breaks = c(1990, 2005, 2020)) +
  scale_y_continuous(labels = labelPct) +
  labs(x = NULL, y = "Anteil unter 3 $/Tag", caption = sourcePoverty)
p
p2 <- p + theme(strip.text = element_text(size = 7), strip.clip = "off")   # local override
p2
# saveFigure(p2, "test_regions", height = 9)          # -> output/figures/test_regions.pdf/.png

# distance country vs. regional estimate in the same year :
countries[regions, on = .(region_name, year), region_pct := i.pct_below_3]
countries[, diff_pp := pct_below_3 - region_pct]


ggplot(data = countries, aes(x = diff_pp, y = region_name)) +
  geom_boxplot()
ggplot(data = countries, aes(x = diff_pp, y = region_name)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_boxplot() +
  scale_y_discrete(labels = regionLabels) +
  labs(x = "Land-Jahr minus Regionalschätzung desselben Jahres (pp)", y = NULL, caption = sourcePoverty)

countryDiff <- countries[, .(mean_diff_pp = mean(diff_pp, na.rm = TRUE)), by = .(country_code, region_name)]
ggplot(countryDiff[!is.nan(mean_diff_pp)], aes(x = mean_diff_pp, y = region_name)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_boxplot(outlier.shape = NA) +
  geom_jitter(height = 0.15, width = 0, size = 1, alpha = 0.5) +
  scale_y_discrete(labels = regionLabels) +
  labs(x = "Mittel über Survey-Jahre: Land minus Regionalschätzung (pp)", y = NULL,
       caption = sourcePoverty)


both <- rbind(
  countries[!is.na(diff_pp), .(region_name, diff = diff_pp, level = "Land-Jahr")],
  countryDiff[!is.nan(mean_diff_pp), .(region_name, diff = mean_diff_pp, level = "Land (Mittel über Survey-Jahre)")]
)
both[, level := factor(level, levels = unique(level))]

ggplot(both, aes(x = diff, y = region_name)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50") +
  geom_boxplot() +
  facet_wrap(~ level, ncol = 2) +          # ncol = 1 -> übereinander
  scale_y_discrete(labels = regionLabels) +
  labs(x = "Land minus Regionalschätzung desselben Jahres (pp)", y = NULL, caption = sourcePoverty)

#
############################


ggplot(regions[year >= 1990], aes(year, pct_below_3)) +
  geom_line(aes(group = region_name), colour = "grey75")
ggplot(regions[year >= 1990], aes(year, pct_below_10)) +
  geom_line(aes(group = region_name), colour = "grey75")


ggplot(regions[year >= 1990], aes(year, pct_below_3)) +
  geom_line(aes(group = region_name), colour = "grey75") +
  geom_line(aes(y = pct_below_10, group = region_name, colour = "10 $/Tag")) +
  geom_line(aes(y = pct_below_40, group = region_name, colour = "40 $/Tag")) +
  scale_colour_manual(values = c("10 $/Tag" = "#E69F00", "40 $/Tag" = "#0072B2")) +
  facet_wrap(~ region_name, ncol = 4, labeller = as_labeller(regionLabels)) +
  labs(colour = NULL)

lineCols   <- c(pct_below_3 = "< 3 $/Tag", pct_below_10 = "< 10 $/Tag", pct_below_40 = "< 40 $/Tag")
regionsSel <- melt(regions[year >= 1990], id.vars = c("region_name", "year"),
                   measure.vars = names(lineCols), variable.name = "line", value.name = "pct")
regionsSel[, line := factor(lineCols[as.character(line)], levels = lineCols)]

ggplot(regionsSel, aes(year, pct, colour = region_name)) +
  geom_line() +
  facet_wrap(~ line, nrow = 1) +
  scale_colour_manual(values = regionColors, labels = regionLabels, breaks = names(regionLabels)) +
  scale_y_continuous(labels = labelPct, limits = c(0, 100)) +
  labs(x = NULL, y = "Anteil unter Armutsgrenze", colour = NULL, caption = sourcePoverty)
#


pick <- c("World", "Sub-Saharan Africa (WB)", "South Asia (WB)", "East Asia and Pacific (WB)")
histDt <- cdf[Country %in% pick & Year %in% c(1990, 2024)]
histDt[, `:=`(zLow = shift(z), FLow = shift(F)), by = .(Country, Year)]
histDt <- histDt[!is.na(zLow)]
histDt[, dens := (F - FLow) / log10(z / zLow)]

ggplot(histDt, aes(xmin = zLow, xmax = z, ymin = 0, ymax = dens, colour = factor(Year))) +
  geom_rect(fill = NA, linewidth = 0.6) +
  geom_vline(xintercept = 3, linetype = "dotted") +
  scale_x_log10(breaks = c(1, 3, 4.2, 8.3, 10, 20, 30, 40)) +
  facet_wrap(~ Country) +
  labs(x = "int-$/Tag (log)", y = "% pro log10-Einheit", colour = NULL,
       caption = "Offene Ränder (< $1, > $40) nicht dargestellt")

# ---- Income distribution from 8 poverty lines: regions, 1990 vs 2024 ----
pick <- c("North America", "Sub-Saharan Africa", "South Asia", "East Asia & Pacific")
yrs  <- c(1990, 2024)
unique(aggregates$region_name)

distDt <- melt(aggregates[region_name %in% pick & year %in% yrs],
               id.vars = c("region_name", "year"), measure.vars = names(povertyLines),
               variable.name = "line", value.name = "pct")
distDt[, z := povertyLines[as.character(line)]]
setorder(distDt, region_name, year, z)

# Histogram with unequal bins: height = share in bin / bin width in log10 -> area = share
distDt[, `:=`(zLow = shift(z), pctLow = shift(pct)), by = .(region_name, year)]
histDt <- distDt[!is.na(zLow)]
histDt[, dens := (pct - pctLow) / log10(z / zLow)]

pHist <- ggplot(histDt, aes(xmin = zLow, xmax = z, ymin = 0, ymax = dens, colour = factor(year))) +
  geom_rect(fill = NA, linewidth = 0.6) +
  geom_vline(xintercept = 3, linetype = "dotted") +
  scale_x_log10(breaks = povertyLines, labels = labelNum) +
  facet_wrap(~ region_name, labeller = as_labeller(regionLabels)) +
  labs(x = "int. $/Tag (log)", y = "% pro log10-Einheit", colour = NULL,
       caption = paste("Ränder < 1 $ und > 40 $ nicht dargestellt.", sourcePoverty))
pHist

# CDF ("poverty incidence curve"): headcount at every line, same data
pCdf <- ggplot(distDt, aes(z, pct, colour = factor(year))) +
  geom_line() + geom_point(size = 1) +
  geom_vline(xintercept = 3, linetype = "dotted") +
  scale_x_log10(breaks = povertyLines, labels = labelNum) +
  scale_y_continuous(labels = labelPct) +
  facet_wrap(~ region_name, labeller = as_labeller(regionLabels)) +
  labs(x = "Armutsgrenze (int. $/Tag, log)", y = "Anteil unter der Grenze", colour = NULL,
       caption = sourcePoverty)
pCdf

# Open tails (not drawable as density): % below $1 and % above $40
dcast(distDt[z %in% c(1, 40)], region_name + year ~ z, value.var = "pct")[, `40` := 100 - `40`][]

## 
ggplot()

