# Lancé dans un processus à part par test-lecture-distante.R : lit par HTTP
# local, avec flux = 4. Un blocage est arrêté par `timeout`.
args <- commandArgs(TRUE) # paquet (sources ou ""), dossier de travail, port, scénario
if (nzchar(args[1])) {
  pkgload::load_all(args[1], quiet = TRUE, helpers = FALSE)
} else {
  library(nemetonsar)
}
w <- args[2]
utils::assignInNamespace("s1_jetons", function(...) function(refuse = NULL) "t=9", "nemetonsar")
lire <- utils::getFromNamespace("s1_lire_images", "nemetonsar")
f <- sprintf("l%02d.tif", 1:17)
d <- as.Date("2018-01-05") + 12 * 0:16
items <- data.frame(id = f, date = d, heure = as.POSIXct(paste(d, "06:00"), tz = "UTC"),
                    serie = "A030", url = paste0("http://127.0.0.1:", args[3], "/", f),
                    traitement = as.POSIXct(NA_real_, tz = "UTC"), somme = "x")
bandes <- lapply(c(4908000, 4902000), function(y) {
  terra::rast(xmin = 601000, xmax = 605000, ymin = y, ymax = y + 3000,
              resolution = 10, crs = "EPSG:32630")
})
if (args[4] == "garde") {
  # 17 images à lire par bande : le dernier lot de 4 * flux n'en a qu'une.
  g <- utils::getFromNamespace("s1_garde", "nemetonsar")(file.path(w, "garde"), 2000)
  for (b in bandes) lire(items, b, flux = 4L, garde = g)
} else {
  # Une seule image (série prolongée), puis une lecture en parallèle.
  lire(items[1, ], bandes[[1]], flux = 4L)
  lire(items, bandes[[2]], flux = 4L)
}
cat("FINI\n")
