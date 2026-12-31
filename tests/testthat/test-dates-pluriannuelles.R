# Mission 427 : dates sûres sur plusieurs années.

p <- parametres_sufosat()
jours <- function(x) as.numeric(as.Date(x, origin = "1970-01-01"))

# Série de 2018 à 2023 tous les 12 jours : coupe (-6 dB) à `coupe`, creux
# passager (-7 dB, 3 images) deux ans avant, sans retour du signal ensuite.
serie_creux <- function() {
  dates <- seq(as.Date("2018-01-05"), as.Date("2023-12-20"), by = 12)
  coupe <- dates[which(dates >= as.Date("2022-06-01"))[1]]
  creux <- which(dates >= as.Date("2020-02-01"))[1]
  v <- ifelse(dates >= coupe, 10^-0.6, 1)
  v[creux + 0:2] <- 10^-0.7
  list(serie = array(v, c(1, 1, length(v))), dates = dates, coupe = coupe,
       creux = dates[creux])
}

test_that("règle par défaut : un creux passager ne date pas la coupe", {
  expect_identical(p$regle_date, "rupture")
  s <- serie_creux()
  r <- rcr_combine_orbites(list(rcr_compute(s$serie, s$dates, p)), p)
  expect_identical(yyddd_vers_date(r$date_min[1]), s$coupe)
  expect_true(r$date_avant[1] < r$date_min[1])
  expect_false(r$date_repli[1])
})

test_that("l'ancienne règle reste choisissable, pixels et ratio inchangés", {
  s <- serie_creux()
  ancien <- parametres_sufosat(regle_date = "premiere_sous_seuil")
  a <- rcr_combine_orbites(list(rcr_compute(s$serie, s$dates, ancien)), ancien)
  n <- rcr_combine_orbites(list(rcr_compute(s$serie, s$dates, p)), p)
  expect_identical(yyddd_vers_date(a$date_min[1]), s$creux)
  expect_identical(a$ratio_min_db, n$ratio_min_db)
})

test_that("rupture : orbite de plus forte baisse, images manquantes comprises", {
  s <- serie_creux()
  plat <- s$serie
  plat[] <- 1
  troue <- s$serie
  troue[1, 1, c(5, 40, 90)] <- NA
  r <- rcr_combine_orbites(list(A = rcr_compute(plat, s$dates, p),
                                B = rcr_compute(troue, s$dates, p)), p)
  expect_identical(r$orbite_date[1], "B")
  expect_identical(yyddd_vers_date(r$date_min[1]), s$coupe)
})

test_that("objet : année la plus représentée, puis médiane de cette année", {
  d <- date_vers_yyddd(as.Date(c("2024-03-01", "2025-04-01", "2025-05-01",
                                 "2026-07-01", "2026-08-01", "2026-09-01")))
  t <- table_objets_blocs(1L, 1L, 6, 100, list(list(cle = 1e5 + d, n = rep(1L, 6))),
                          list(list(lab = 1L, lin = 0.2)), p)
  expect_identical(yyddd_vers_date(t$date_mediane), as.Date("2026-08-01"))
  expect_equal(t$part_date_proche, 3 / 6)     # à 365 j au plus du 2026-08-01
  expect_true(t$date_peu_sure)
  ancien <- parametres_sufosat(date_objet = "mediane")
  t2 <- table_objets_blocs(1L, 1L, 6, 100, list(list(cle = 1e5 + d, n = rep(1L, 6))),
                           list(list(lab = 1L, lin = 0.2)), ancien)
  expect_identical(yyddd_vers_date(t2$date_mediane), as.Date("2025-05-01"))
})

# Deux objets de 4 pixels sur une grille Lambert-93.
carte <- function(dates1, dates2) {
  r <- terra::rast(nrows = 2, ncols = 5, xmin = 0, xmax = 50, ymin = 0, ymax = 20,
                   crs = "EPSG:2154")
  o <- terra::setValues(r, c(1, 1, NA, 2, 2, 1, 1, NA, 2, 2))
  v <- c(dates1[1:2], NA, dates2[1:2], dates1[3:4], NA, dates2[3:4])
  d <- terra::setValues(r, date_vers_yyddd(as.Date(v)))
  list(objets = o, dates = d)
}

test_that("objets_brules : brûlé à dates étalées retiré, coupe antérieure gardée", {
  skip_if_not_installed("terra")
  m <- carte(c("2024-04-01", "2025-04-01", "2026-08-01", "2026-09-01"),
             rep("2024-05-01", 4))
  feu <- terra::as.polygons(terra::ext(0, 50, 0, 20), crs = "EPSG:2154")
  terra::values(feu) <- data.frame(annee = 2026L)
  res <- objets_brules(m$dates, m$objets, feu)
  expect_identical(res$identifiant[res$retire], 1L)
  expect_identical(res$annee_objet, c(2026L, 2024L))
  # Mêmes résultats depuis des fichiers.
  f <- c(tempfile(fileext = ".tif"), tempfile(fileext = ".tif"), tempfile(fileext = ".gpkg"))
  terra::writeRaster(m$dates, f[1], datatype = "INT4S")
  terra::writeRaster(m$objets, f[2], datatype = "INT4S")
  terra::writeVector(feu, f[3])
  expect_equal(objets_brules(f[1], f[2], f[3]), res)
})

test_that("objets_brules refuse des grilles différentes, accepte une carte vide", {
  skip_if_not_installed("terra")
  m <- carte(rep("2024-04-01", 4), rep("2024-05-01", 4))
  feu <- terra::as.polygons(terra::ext(0, 50, 0, 20), crs = "EPSG:2154")
  terra::values(feu) <- data.frame(annee = 2026L)
  expect_error(objets_brules(terra::aggregate(m$dates, 2), m$objets, feu), "grille")
  vide <- terra::setValues(m$objets, NA)
  expect_identical(nrow(objets_brules(m$dates, vide, feu)), 0L)
})

# Pas de 12 jours puis de 6 (S1C et S1D), saison de +-1,5 dB.
serie_saison <- function(chute, coupe = as.Date("2024-03-01")) {
  dates <- c(seq(as.Date("2018-01-03"), as.Date("2026-06-28"), by = 12),
             seq(as.Date("2026-07-04"), as.Date("2026-12-28"), by = 6))
  saison <- 1.5 * cos(2 * pi * (as.numeric(format(dates, "%j")) - 20) / 365)
  v <- 10^((saison - chute * (dates >= coupe)) / 10)
  list(serie = array(v, c(1, 1, length(v))), dates = dates, coupe = coupe)
}
rupture <- function(s, troue) {
  if (troue) s$serie[1, 1, c(7, 100, 270)] <- NA
  rcr_compute(s$serie, s$dates, p)
}

# Sans coupe, le minimum reste arbitraire (et attiré vers la fin de série) :
# c'est la taille de la fausse baisse qui compte. Avec 30 images : -0,8 dB.
test_that("passage à 6 jours : la saison ne fait pas une coupe à la fin de série", {
  for (troue in c(FALSE, TRUE)) {
    expect_gt(rupture(serie_saison(0), troue)$ratio_rupture_db[1], -0.6)
  }
})

test_that("passage à 6 jours : une coupe d'avant la bascule garde sa date", {
  s <- serie_saison(0.7)
  for (troue in c(FALSE, TRUE)) {
    d <- yyddd_vers_date(rupture(s, troue)$date_rupture[1])
    expect_lt(abs(jours(d) - jours(s$coupe)), 45)
  }
})

test_that("fenêtre en jours : au moins xa images de chaque côté", {
  s <- serie_saison(2)
  q <- parametres_sufosat(jours_rupture = 1L)
  r <- rcr_compute(s$serie, s$dates, q)
  expect_lt(abs(jours(yyddd_vers_date(r$date_rupture[1])) - jours(s$coupe)), 45)
  expect_error(parametres_sufosat(jours_rupture = 0), "`jours_rupture`")
})
