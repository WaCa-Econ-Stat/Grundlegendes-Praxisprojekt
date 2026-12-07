# Run from the project root using source("run_all.R") or Rscript run_all.R.
# Raw data -> cleaned data -> figures, figure data and checks.
local({
  source("R/01_data_prep.R", local = new.env(), encoding = "UTF-8")

  rawFiles <- list.files("data", pattern = "\\.csv$", full.names = TRUE)
  dir.create("output/checks", recursive = TRUE, showWarnings = FALSE)
  data.table::fwrite(data.table::data.table(file = rawFiles, md5 = unname(tools::md5sum(rawFiles))),
                    "output/checks/input_files.csv")

  figScripts <- list.files("R", pattern = "^fig_.*\\.R$", full.names = TRUE)
  stopifnot(length(figScripts) > 0L)
  for (script in figScripts) {
    message("Running ", script)
    source(script, local = new.env(), encoding = "UTF-8")
  }
  writeLines(capture.output(sessionInfo()), "output/checks/session_info.txt")
})
