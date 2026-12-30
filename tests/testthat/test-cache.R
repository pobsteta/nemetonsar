# Mission 414 a : images Sentinel-1 gardées d'un calcul à l'autre. Sans
# réseau : la recherche, le jeton et la lecture d'une tranche sont remplacés.
# La lecture garde la vraie boucle de s1_lire() (écriture, assemblage).

# Catalogue simulé : deux orbites, `n` dates, traitement daté.
catalogue <- function(env) {
  function(emprise, date_debut, date_fin, parametres = parametres_sufosat()) {
    d <- seq(as.Date("2018-01-05"), as.Date("2020-06-30"), by = 24)
    t <- expand.grid(date = d, serie = c("A030", "D008"), stringsAsFactors = FALSE)
    t$id <- paste(t$serie, t$date, sep = "_")
    t$heure <- as.POSIXct(paste(t$date, "06:00:00"), tz = "UTC")
    t$capteur <- "S1A"
    t$url <- paste0("https://exemple.invalid/", t$id, ".tif")
    # Comme le catalogue réel : pas de date de traitement, une somme.
    t$traitement <- as.POSIXct(NA_real_, tz = "UTC")
    t$traitement[t$id %in% env$retraite] <- as.POSIXct("2022-01-01", tz = "UTC")
    t$somme <- paste0("somme-", t$id)
    t$somme[t$id %in% env$republie] <- "autre-somme"
    deplace <- t$id %in% env$deplace
    t$url[deplace] <- sub("invalid/", "invalid/v2/", t$url[deplace])
    t <- t[t$date >= as.Date(date_debut) & t$date <= as.Date(date_fin), ]
    attr(t, "attribution") <- "Contains modified Copernicus Sentinel data (test)."
    t
  }
}

# Lecture simulée d'une tranche : valeur qui ne dépend que de l'image et de la
# position du pixel ; une chute de 8 dB après le 2019-07-01 dans un carré.
lire_simule <- function(env) {
  function(adresse, grille, methode) {
    env$lus <- c(env$lus, sub("\\?.*$", "", basename(adresse)))
    date <- as.Date(regmatches(adresse, regexpr("\\d{4}-\\d{2}-\\d{2}", adresse)))
    xy <- terra::xyFromCell(grille, seq_len(terra::ncell(grille)))
    v <- 0.2 * (1 + 0.05 * sin(xy[, 1] / 7 + xy[, 2] / 11 + as.numeric(date)))
    coupe <- date > as.Date("2019-07-01") &
      (floor(xy[, 1] / 100) %% 2 == 0) & (floor(xy[, 2] / 100) %% 2 == 0)
    v[coupe] <- v[coupe] * 0.15
    r <- terra::rast(grille, nlyrs = 1L)
    terra::values(r) <- v
    list(raster = r, sans_unite = 0L)
  }
}

# Met en place les remplacements ; rend l'environnement qui compte les lectures.
simuler <- function(frame = parent.frame()) {
  skip_if_not_installed("rstac")
  env <- new.env()
  env$lus <- character(0)
  testthat::local_mocked_bindings(
    s1_rechercher = catalogue(env),
    s1_lire_un = lire_simule(env),
    s1_jetons = function(fichier, ...) function(refuse = NULL) "sig=SECRETDETEST",
    .env = frame
  )
  env
}

aoi_test <- function(cote = 300) {
  centre <- terra::project(terra::vect(cbind(-0.80, 44.20), crs = "EPSG:4326"), "EPSG:2154")
  terra::buffer(centre, cote, capstyle = "square")
}

calcul <- function(fin, images = NULL, ..., aoi = aoi_test(), h = 40L) {
  d <- tempfile("run-")
  res <- suppressMessages(nemetonsar_run(aoi, "2019-01-01", fin, d, dossier_images = images,
                                         hauteur_bande = h, flux = 1L, processus = 1L, ...))
  res$dossier <- d
  res
}

cartes <- function(res) {
  r <- lapply(res$fichiers[c("dates", "ratio", "objets_raster")], function(f) {
    terra::values(terra::rast(f))
  })
  g <- file.path(res$dossier, "objets.gpkg")
  if (file.exists(g)) r$objets <- as.data.frame(terra::vect(g), geom = "WKT")
  r
}

tifs <- function(d) list.files(d, pattern = "\\.tif$", recursive = TRUE, full.names = TRUE)

test_that("un calcul prolongé ne lit que les images absentes et rend la même carte", {
  env <- simuler()
  images <- tempfile("img-")
  un <- calcul("2019-12-31", images)
  expect_gt(length(env$lus), 0L)
  n1 <- length(env$lus)

  env$lus <- character(0)
  deux <- calcul("2020-06-30", images)
  nouvelles <- as.Date(regmatches(env$lus, regexpr("\\d{4}-\\d{2}-\\d{2}", env$lus)))
  expect_gt(length(nouvelles), 0L)
  expect_true(all(nouvelles > as.Date("2019-12-31")))
  n2 <- length(env$lus)

  env$lus <- character(0)
  trois <- calcul("2020-06-30")
  expect_equal(length(env$lus), n1 + n2)
  expect_identical(cartes(deux), cartes(trois))
  expect_gt(sum(!is.na(cartes(trois)$objets_raster)), 0L)
  expect_gt(nrow(cartes(trois)$objets), 0L)
  expect_null(trois$images)
  expect_equal(deux$images$fichiers_reutilises, n1)
  expect_equal(deux$images$fichiers_lus, n2)
  # Rien à lire : aucune lecture, aucun jeton demandé.
  env$lus <- character(0)
  testthat::local_mocked_bindings(s1_jetons = function(...) stop("jeton demandé"))
  quatre <- calcul("2020-06-30", images)
  expect_length(env$lus, 0L)
  expect_identical(cartes(quatre), cartes(trois))
})

test_that("sans dossier d'images, rien n'est gardé", {
  env <- simuler()
  r <- calcul("2019-12-31")
  expect_false(dir.exists(file.path(r$dossier, "tuiles", "30TXQ", "s1")))
  expect_length(list.files(r$dossier, pattern = "\\d{4}-\\d{2}-\\d{2}\\.tif$", recursive = TRUE), 0L)
})

test_that("image corrompue, fiche absente ou image retraitée au catalogue : relue", {
  env <- simuler()
  images <- tempfile("img-")
  un <- calcul("2019-03-31", images)
  f <- tifs(images)
  writeBin(as.raw(1:100), f[1])
  unlink(sub("tif$", "cle", f[2]))
  env$retraite <- "D008_2019-01-24"
  env$republie <- "A030_2019-01-24"
  env$deplace <- "A030_2019-02-17"
  env$lus <- character(0)
  deux <- calcul("2019-03-31", images)
  nb_bandes <- deux$tuiles$nb_bandes
  # deux fichiers abîmés, plus trois images republiées sur chaque bande
  expect_equal(length(env$lus), 2L + 3L * nb_bandes)
  expect_identical(cartes(un), cartes(deux))
})

test_that("emprise, hauteur de bande ou méthode changée : tout est relu", {
  env <- simuler()
  images <- tempfile("img-")
  calcul("2019-03-31", images)
  n <- length(env$lus)
  env$lus <- character(0)
  r <- calcul("2019-03-31", images, aoi = aoi_test(350))
  expect_equal(r$images$fichiers_reutilises, 0L)
  r <- calcul("2019-03-31", images, h = NULL)
  expect_equal(r$images$fichiers_reutilises, 0L)
  env$lus <- character(0)
  testthat::local_mocked_bindings(s1_version_lecture = 999L)
  calcul("2019-03-31", images)
  expect_equal(length(env$lus), n)
})

test_that("coupure pendant l'écriture ou disque plein : pas d'image tronquée, pas d'échec", {
  env <- simuler()
  images <- tempfile("img-")
  # Disque plein : la copie écrit la moitié du fichier.
  testthat::local_mocked_bindings(s1_copier = function(de, vers) {
    writeBin(readBin(de, "raw", file.size(de) %/% 2), vers)
    FALSE
  })
  r <- calcul("2019-03-31", images)
  expect_length(list.files(images, pattern = "\\.(tif|cle|tmp)$|tmp", recursive = TRUE), 0L)
  expect_gt(r$images$fichiers_non_gardes_echec, 0L)
  expect_identical(cartes(r), cartes(calcul("2019-03-31")))
  expect_true(any(grepl("\u00e9criture impossible", readLines(r$journal, encoding = "UTF-8"))))
})

test_that("coupure entre l'image et sa fiche : l'image est relue", {
  env <- simuler()
  images <- tempfile("img-")
  testthat::local_mocked_bindings(s1_ecrire_fiche = function(...) stop("coupure"))
  calcul("2019-03-31", images)
  expect_length(list.files(images, pattern = "\\.cle$", recursive = TRUE), 0L)
})

test_that("la limite est respectée et dite, sans échouer", {
  env <- simuler()
  images <- tempfile("img-")
  r <- calcul("2019-03-31", images, limite_images_mo = 0.02)
  f <- list.files(images, pattern = "\\.(tif|cle)$", recursive = TRUE, full.names = TRUE)
  expect_lte(sum(file.size(f)), 0.02e6)
  expect_gt(length(tifs(images)), 0L)
  expect_gt(r$images$fichiers_non_gardes_limite, 0L)
  expect_true(any(grepl("limite", readLines(r$journal, encoding = "UTF-8"))))
})

test_that("ni jeton ni adresse dans le dossier ou le journal ; attribution jointe", {
  env <- simuler()
  images <- tempfile("img-")
  r <- calcul("2019-03-31", images)
  fiches <- list.files(images, pattern = "\\.(cle|txt)$", recursive = TRUE, full.names = TRUE)
  texte <- c(unlist(lapply(fiches, readLines, warn = FALSE)), readLines(r$journal, warn = FALSE),
             list.files(images, recursive = TRUE))
  expect_false(any(grepl("sig=|SECRET|exemple\\.invalid", texte)))
  expect_match(paste(readLines(file.path(images, "ATTRIBUTION.txt")), collapse = " "), "Copernicus")
})

test_that("la taille est dite avant la lecture", {
  env <- simuler()
  msg <- testthat::capture_messages(
    nemetonsar_run(aoi_test(), "2019-01-01", "2019-03-31", tempfile("run-"),
                   dossier_images = tempfile("img-"), flux = 1L, processus = 1L))
  expect_match(paste(msg, collapse = ""), "au plus .* Mo")
})

test_that("nemetonsar_images() compte les images manquantes et la place", {
  env <- simuler()
  images <- tempfile("img-")
  avant <- nemetonsar_images(aoi_test(), "2019-01-01", "2019-12-31", images, hauteur_bande = 40L)
  expect_gt(avant$nb_images, 0L)
  expect_equal(avant$nb_manquantes, avant$nb_images)
  expect_equal(avant$place_mo, 0)
  expect_false(dir.exists(images))
  calcul("2019-12-31", images)
  apres <- nemetonsar_images(aoi_test(), "2019-01-01", "2019-12-31", images, hauteur_bande = 40L)
  expect_equal(apres$nb_manquantes, 0L)
  expect_gt(apres$place_mo, 0)
  expect_length(apres$autres, 0L)
  plus <- nemetonsar_images(aoi_test(), "2019-01-01", "2020-06-30", images, hauteur_bande = 40L)
  expect_equal(plus$nb_manquantes, plus$nb_images - apres$nb_images)
  autre <- nemetonsar_images(aoi_test(350), "2019-01-01", "2019-12-31", images, hauteur_bande = 40L)
  expect_equal(autre$nb_manquantes, autre$nb_images)
  expect_gt(length(autre$autres), 0L)
})

test_that("arguments refusés", {
  expect_error(calcul("2019-03-31", tempfile(), lire_images = function(...) NULL), "lire_images")
  expect_error(calcul("2019-03-31", 12), "dossier_images")
  expect_error(calcul("2019-03-31", tempfile(), limite_images_mo = -1), "limite_images_mo")
})

# Reprise 1 ------------------------------------------------------------------

test_that("flux > 1 : aucune tranche n'est lue par le processus principal", {
  skip_on_os("windows")
  env <- simuler()
  trace <- tempfile()
  simulee <- lire_simule(env)
  testthat::local_mocked_bindings(s1_lire_un = function(adresse, grille, methode) {
    cat(Sys.getpid(), "\n", file = trace, append = TRUE, sep = "")
    simulee(adresse, grille, methode)
  })
  items <- catalogue(env)(NULL, "2019-01-01", "2019-03-31")
  grille <- terra::rast(xmin = 0, xmax = 300, ymin = 0, ymax = 300,
                        resolution = 10, crs = "EPSG:32630")
  s1_lire(items[1, ], grille, flux = 4L)
  s1_lire(items, grille, flux = 4L)
  expect_false(as.character(Sys.getpid()) %in% readLines(trace))
})

test_that("copie de travail abîmée d'une image reprise : l'image est relue", {
  env <- simuler()
  images <- tempfile("img-")
  un <- calcul("2019-03-31", images)
  # La copie de travail réussit « en apparence » mais est tronquée.
  testthat::local_mocked_bindings(s1_copier = function(de, vers) {
    ok <- file.copy(de, vers, overwrite = TRUE)
    if (!grepl("\\.tmp$", vers)) writeBin(readBin(vers, "raw", 100L), vers)
    ok
  })
  env$lus <- character(0)
  deux <- calcul("2019-03-31", images)
  expect_equal(deux$images$fichiers_reutilises, 0L)
  expect_gt(length(env$lus), 0L)
  expect_identical(cartes(un), cartes(deux))
})

test_that("ATTRIBUTION.txt est là dès la première image gardée, même si le calcul casse", {
  env <- simuler()
  images <- tempfile("img-")
  simulee <- lire_simule(env)
  testthat::local_mocked_bindings(s1_lire_un = function(adresse, grille, methode) {
    if (length(env$lus) >= 6L) stop("coupure")
    simulee(adresse, grille, methode)
  })
  expect_error(calcul("2019-03-31", images), "coupure")
  expect_gt(length(tifs(images)), 0L)
  expect_match(readLines(file.path(images, "ATTRIBUTION.txt")), "Copernicus")
})

test_that("les .tmp anciens de nemetonsar sont effacés, pas les autres", {
  images <- tempfile("img-")
  d <- file.path(images, "30TXQ", "x1_y2_3x4", "s1_A030")
  dir.create(d, recursive = TRUE)
  anciens <- c(file.path(d, c("2019-01-05.tif.12.tmp", "2019-01-05.cle.12.tmp")),
               file.path(images, "ATTRIBUTION.12.tmp"))
  autres <- c(file.path(d, c("notes.tmp", "2019-01-05.tif")), file.path(images, "a.tmp"))
  recent <- file.path(d, "2019-01-17.tif.99.tmp")
  file.create(c(anciens, autres, recent))
  Sys.setFileTime(d, Sys.time())
  for (f in c(anciens, autres)) Sys.setFileTime(f, Sys.time() - 2 * 86400)
  s1_garde(images, 2000)
  expect_false(any(file.exists(anciens)))
  expect_true(all(file.exists(c(autres, recent))))
})

test_that("nemetonsar_images() refuse une hauteur de bande invalide", {
  for (h in list(0, 1.5, "a", c(1, 2), NA)) {
    expect_error(nemetonsar_images(aoi_test(), "2019-01-01", "2019-03-31", tempfile(),
                                   hauteur_bande = h), "hauteur_bande")
  }
})
