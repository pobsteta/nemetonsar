# Mission 414 a, reprise 1 : avec flux > 1, le processus principal ne lit
# jamais sur le réseau ; les processus créés après une telle lecture se
# figeaient. Serveur HTTP local, sous-processus limité en temps.

lancer <- function(scenario) {
  skip_on_os(c("windows", "mac"))
  skip_on_cran()
  skip_if_not_installed("rstac")
  python <- Sys.which("python3")
  limite <- Sys.which("timeout")
  skip_if(!nzchar(python) || !nzchar(limite), "python3 ou timeout absent")
  w <- tempfile("distant-")
  dir.create(file.path(w, "www"), recursive = TRUE)
  set.seed(2)
  src <- terra::rast(nrows = 1200, ncols = 600, xmin = 600000, xmax = 606000,
                     ymin = 4900000, ymax = 4912000, crs = "EPSG:32630")
  terra::values(src) <- runif(terra::ncell(src), 0.05, 0.3)
  f <- file.path(w, "www", sprintf("l%02d.tif", 1:17))
  terra::writeRaster(src, f[1], filetype = "COG", datatype = "FLT4S",
                     gdal = c("COMPRESS=DEFLATE", "OVERVIEWS=NONE"))
  file.copy(f[1], f[-1])
  fiche <- file.path(w, "serveur")
  system2(python, c("-I", shQuote(test_path("fixtures", "serveur-http.py")),
                    shQuote(file.path(w, "www")), shQuote(fiche)),
          wait = FALSE, stdout = FALSE, stderr = FALSE)
  for (i in 1:100) if (file.exists(fiche)) break else Sys.sleep(0.1)
  skip_if_not(file.exists(fiche), "serveur local non démarré")
  serveur <- as.integer(readLines(fiche))
  on.exit({
    tools::pskill(serveur[2])
    unlink(w, recursive = TRUE)
  })
  sources <- normalizePath(test_path("..", ".."))
  if (!file.exists(file.path(sources, "R", "s1.R"))) sources <- ""
  # `timeout` arrête tout le groupe, processus enfants figés compris.
  suppressWarnings(system2(
    limite, c("-k", "5", "90", shQuote(file.path(R.home("bin"), "Rscript")),
              shQuote(test_path("fixtures", "lecture-distante.R")),
              shQuote(sources), shQuote(w), serveur[1], scenario),
    stdout = TRUE, stderr = TRUE,
    env = c("no_proxy=127.0.0.1",
            paste0("R_LIBS=", shQuote(paste(.libPaths(), collapse = ":"))))))
}

test_that("17 images gardées, deux bandes, flux 4 : la lecture ne se fige pas", {
  expect_true("FINI" %in% lancer("garde"))
})

test_that("une seule image puis une lecture en parallèle : pas de blocage", {
  expect_true("FINI" %in% lancer("seule"))
})
