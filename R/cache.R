# Images Sentinel-1 gardées d'un calcul à l'autre (mission 414, ADR 0005).
#
# Forme du dossier :
#   <dossier_images>/ATTRIBUTION.txt
#   <dossier_images>/<mgrs>/x<xmin>_y<ymax>_<ncol>x<nrow>/s1_<serie>/<AAAA-MM-JJ>.tif
#                                                        ... et <AAAA-MM-JJ>.cle
# Un dossier « x..._y... » est une grille de lecture (une bande de la tuile,
# ou la tuile entière). La fiche `.cle` dit ce qui doit être identique pour
# que l'image serve, et la somme MD5 du fichier.

# À augmenter à tout changement de la façon dont s1_lire() lit ou écrit une
# image : les images gardées avant sont alors relues.
s1_version_lecture <- 1L

# Limite par défaut du dossier d'images, en Mo (une forêt de quelques km² en
# prend quelques centaines).
s1_limite_images_mo <- 2000

# Bandes de lignes d'une tuile de `nl` lignes (NULL : tuile entière).
bandes_tuile <- function(nl, hauteur_bande) {
  if (is.null(hauteur_bande)) return(NULL)
  h <- as.integer(min(hauteur_bande, nl))
  debuts <- seq(1L, nl, by = h)
  data.frame(debut = debuts, n = pmin(h, nl - debuts + 1L))
}

# Grilles sur lesquelles nemetonsar_run() lit les images d'une tuile.
grilles_lecture <- function(grille, hauteur_bande, rf) {
  bandes <- bandes_tuile(terra::nrow(grille), hauteur_bande)
  if (is.null(bandes)) return(list(grille))
  lapply(seq_len(nrow(bandes)), function(b) {
    lu <- bande_bordee(bandes$debut[b], bandes$n[b], rf, terra::nrow(grille))
    grille_lignes(grille, lu$debut, lu$n)
  })
}

s1_nom_grille <- function(grille) {
  sprintf("x%.0f_y%.0f_%dx%d", terra::xmin(grille), terra::ymax(grille),
          as.integer(terra::ncol(grille)), as.integer(terra::nrow(grille)))
}

# Image gardée d'une orbite et d'une date sur `grille`, sans extension.
s1_chemin_garde <- function(dossier, grille, serie, jour) {
  file.path(dossier, s1_nom_grille(grille), paste0("s1_", serie), format(jour))
}

# Ce qui doit être identique pour réutiliser une image : grille, méthode de
# lecture (et logiciels qui calculent les valeurs), tranches et date de
# traitement, somme de contrôle et chemin du fichier source au catalogue. NULL si `items` ne le dit pas (pas
# de colonne `id` ou `traitement`) : l'image n'est alors ni reprise ni
# gardée. Ni hôte ni jeton n'y entrent.
s1_cle <- function(tranches, grille, methode) {
  if (!all(c("id", "traitement") %in% names(tranches))) return(NULL)
  logiciels <- terra::gdal(lib = "all")
  somme <- if ("somme" %in% names(tranches)) tranches$somme else NA_character_
  # Chemin du fichier source, sans hôte ni jeton : il porte l'identifiant du
  # produit, qui change quand l'image est republiée.
  chemin <- sub("^[a-z]+://[^/]*", "", sub("\\?.*$", "", as.character(tranches$url)))
  c(
    paste0("version_lecture=", s1_version_lecture),
    paste0("methode=", methode),
    paste0("logiciels=terra ", getNamespaceVersion("terra"), " ; ",
           paste(logiciels, collapse = " ; ")),
    paste0("crs=", gsub("[[:space:]]+", " ", terra::crs(grille))),
    paste0("grille=", paste(sprintf("%.6f", as.vector(terra::ext(grille))), collapse = " "),
           " ; ", terra::ncol(grille), " x ", terra::nrow(grille)),
    paste0("tranche=", tranches$id, " ; ",
           format(tranches$heure, "%Y-%m-%dT%H:%M:%S", tz = "UTC"), " ; traitement ",
           format(tranches$traitement, "%Y-%m-%dT%H:%M:%S", tz = "UTC"),
           " ; somme ", somme, " ; fichier ", chemin)
  )
}

# Fiche de l'image gardée `base` si elle peut servir (même clé, fichier
# intact) : list(sans_unite) ; sinon NULL.
s1_image_valide <- function(base, cle) {
  tif <- paste0(base, ".tif")
  fiche <- paste0(base, ".cle")
  if (is.null(cle) || !file.exists(tif) || !file.exists(fiche)) return(NULL)
  l <- tryCatch(suppressWarnings(readLines(fiche, warn = FALSE, encoding = "UTF-8")),
                error = function(e) character(0))
  if (length(l) != length(cle) + 2L || !identical(enc2utf8(l[-(1:2)]), enc2utf8(cle))) return(NULL)
  if (!identical(l[1], paste0("md5=", unname(tools::md5sum(tif))))) return(NULL)
  sans <- suppressWarnings(as.integer(sub("^sans_unite=", "", l[2])))
  if (is.na(sans)) return(NULL)
  list(sans_unite = sans, md5 = sub("^md5=", "", l[1]))
}

s1_copier <- function(de, vers) file.copy(de, vers, overwrite = TRUE)

s1_ecrire_fiche <- function(lignes, vers) {
  con <- file(vers, open = "wb")
  on.exit(close(con))
  writeLines(enc2utf8(lignes), con, useBytes = TRUE)
}

# Contexte du dossier d'images d'un calcul : limite, place prise et
# compteurs (un fichier = une orbite, une date et une grille de lecture).
s1_garde <- function(dossier, limite_mo) {
  g <- new.env()
  g$racine <- dossier
  g$dossier <- dossier # <racine>/<mgrs>, posé par run_tuile()
  g$limite <- limite_mo * 1e6
  g$octets <- s1_octets(dossier)
  g$reutilises <- 0L
  g$lus <- 0L
  g$gardes <- 0L
  g$refus_limite <- 0L
  g$echecs <- 0L
  g$annees <- character(0) # années des images gardées par ce calcul
  s1_nettoyer_tmp(dossier)
  g
}

# Efface les fichiers provisoires qu'un arrêt brutal a laissés : seulement
# aux noms et aux places que nemetonsar écrit, et vieux de plus d'un jour (une
# écriture en cours dure quelques secondes).
s1_nettoyer_tmp <- function(dossier, age_s = 86400) {
  f <- list.files(dossier, pattern = "\\.[0-9]+\\.tmp$", recursive = TRUE)
  motif <- paste0("^(ATTRIBUTION|[^/]+/x-?[0-9]+_y-?[0-9]+_[0-9]+x[0-9]+/s1_[^/]+/",
                  "[0-9]{4}-[0-9]{2}-[0-9]{2}\\.(tif|cle))\\.[0-9]+\\.tmp$")
  f <- file.path(dossier, f[grepl(motif, f)])
  age <- as.numeric(difftime(Sys.time(), file.mtime(f), units = "secs"))
  unlink(f[!is.na(age) & age > age_s])
}

s1_octets <- function(dossier) {
  f <- list.files(dossier, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  sum(file.size(f), na.rm = TRUE)
}

# Garde l'image `fichier` sous `base` : écriture sous un nom provisoire puis
# renommage, l'image d'abord et sa fiche ensuite (entre les deux, la somme
# MD5 ne concorde pas : l'image sera relue). Ne fait jamais échouer le calcul.
s1_garder <- function(g, fichier, base, cle, sans_unite) {
  if (is.null(cle)) return(invisible(FALSE))
  tif <- paste0(base, ".tif")
  fiche <- paste0(base, ".cle")
  anciens <- sum(file.size(c(tif, fiche)), na.rm = TRUE)
  tmp <- paste0(c(tif, fiche), ".", Sys.getpid(), ".tmp")
  on.exit(unlink(tmp), add = TRUE)
  ok <- tryCatch(suppressWarnings({
    lignes <- c(paste0("md5=", unname(tools::md5sum(fichier))),
                paste0("sans_unite=", sans_unite), cle)
    nouveaux <- file.size(fichier) + sum(nchar(enc2utf8(lignes), type = "bytes") + 1L)
    if (g$octets - anciens + nouveaux > g$limite) {
      g$refus_limite <- g$refus_limite + 1L
      return(invisible(FALSE))
    }
    dir.create(dirname(base), showWarnings = FALSE, recursive = TRUE)
    s1_copier(fichier, tmp[1]) &&
      identical(unname(tools::md5sum(tmp[1])), unname(tools::md5sum(fichier))) &&
      file.rename(tmp[1], tif) && {
        s1_ecrire_fiche(lignes, tmp[2])
        file.rename(tmp[2], fiche)
      }
  }), error = function(e) FALSE)
  g$octets <- g$octets - anciens + sum(file.size(c(tif, fiche)), na.rm = TRUE)
  if (ok) g$gardes <- g$gardes + 1L else g$echecs <- g$echecs + 1L
  # L'attribution accompagne le dossier dès la première image, au cas où le
  # calcul n'irait pas au bout.
  annee <- substr(basename(base), 1L, 4L)
  if (ok && !annee %in% g$annees) {
    g$annees <- c(g$annees, annee)
    s1_ecrire_attribution(g$racine)
  }
  invisible(ok)
}

# Attribution Sentinel-1 à la racine du dossier, d'après les dates gardées.
s1_ecrire_attribution <- function(dossier) {
  f <- list.files(dossier, pattern = "^\\d{4}-\\d{2}-\\d{2}\\.tif$", recursive = TRUE)
  if (length(f) == 0L) return(invisible(FALSE))
  tmp <- file.path(dossier, paste0("ATTRIBUTION.", Sys.getpid(), ".tmp"))
  on.exit(unlink(tmp))
  invisible(tryCatch(suppressWarnings({
    s1_ecrire_fiche(s1_attribution(as.Date(sub("\\.tif$", "", basename(f)))), tmp)
    file.rename(tmp, file.path(dossier, "ATTRIBUTION.txt"))
  }), error = function(e) FALSE))
}

# Images (orbite et date) d'une tuile dont au moins une grille de lecture
# n'a pas d'image gardée utilisable. `dossier` : <dossier_images>/<mgrs>.
s1_manquantes <- function(items, grilles, dossier, methode = "bilinear") {
  if (nrow(items) == 0L) return(list(nb = 0L, manquantes = 0L, cellules = 0))
  items <- items[order(items$serie, items$date, items$heure), , drop = FALSE]
  cles <- paste(items$serie, format(items$date))
  manquantes <- logical(0)
  cellules <- 0
  for (k in unique(cles)) {
    t <- items[cles == k, , drop = FALSE]
    absent <- vapply(grilles, function(g) {
      is.null(s1_image_valide(s1_chemin_garde(dossier, g, t$serie[1], t$date[1]),
                              s1_cle(t, g, methode)))
    }, logical(1))
    manquantes[k] <- any(absent)
    cellules <- cellules + sum(vapply(grilles[absent], terra::ncell, numeric(1)))
  }
  list(nb = length(manquantes), manquantes = sum(manquantes), cellules = cellules)
}

valide_hauteur_bande <- function(hauteur_bande) {
  if (!is.null(hauteur_bande) &&
      (!est_scalaire_num(hauteur_bande) || !is.finite(hauteur_bande) || hauteur_bande < 1 ||
       hauteur_bande != round(hauteur_bande))) {
    stop("`hauteur_bande` doit \u00eatre NULL ou un entier au moins \u00e9gal \u00e0 1.", call. = FALSE)
  }
}

valide_dossier_images <- function(dossier_images) {
  if (!is.character(dossier_images) || length(dossier_images) != 1L ||
      is.na(dossier_images) || !nzchar(dossier_images)) {
    stop("`dossier_images` doit \u00eatre NULL ou un chemin (cha\u00eene de caract\u00e8res).", call. = FALSE)
  }
}

#' Images Sentinel-1 manquantes d'un dossier d'images gardées
#'
#' Avant un calcul, dit combien d'images [nemetonsar_run()] aurait à lire sur
#' le réseau avec ce `dossier_images`, et la place que le dossier occupe.
#' Seul le catalogue est interrogé : aucune image n'est lue, rien n'est écrit.
#'
#' Une « image » est une orbite et une date d'une tuile. Elle manque si elle
#' n'a jamais été gardée, ou si la grille (emprise de l'AOI,
#' `hauteur_bande`, filtre), la méthode de lecture, les tranches ou leur date
#' de traitement, somme ou chemin au catalogue ont changé, ou si le fichier est
#' abîmé.
#' Donner les mêmes `aoi`, dates, `parametres` et `hauteur_bande` qu'à
#' [nemetonsar_run()].
#'
#' @inheritParams nemetonsar_run
#' @param dossier_images Dossier des images gardées (il peut ne pas exister).
#'
#' @return Une liste :
#'   - `nb_images` : images que le calcul utilise ;
#'   - `nb_manquantes` : celles qu'il lirait sur le réseau ;
#'   - `manquantes_max_mo` : place qu'elles prendraient au plus (4 octets
#'     par cellule, avant compression), en Mo ;
#'   - `place_mo` : place occupée par `dossier_images`, en Mo ;
#'   - `autres` : dossiers de grilles gardées que ce calcul n'utilise pas
#'     (ancienne emprise, autre réglage). nemetonsar ne les efface pas ;
#'     l'appelant peut le faire. Ils comptent dans la limite.
#'
#' @export
nemetonsar_images <- function(aoi, date_debut, date_fin, dossier_images,
                              parametres = parametres_sufosat(),
                              hauteur_bande = 512L) {
  valide_dossier_images(dossier_images)
  valide_hauteur_bande(hauteur_bande)
  p <- valide_parametres(parametres)
  periode <- valide_periode(date_debut, date_fin)
  debut_images <- min(periode[1], as.Date(sprintf("%d-01-01", p$annee_noyau)))
  prep <- aoi_preparer(aoi, resolution_m = 10)
  rf <- (p$fenetre_filtre - 1L) %/% 2L
  nb <- 0L
  manquantes <- 0L
  cellules <- 0
  utiles <- character(0)
  for (i in seq_len(nrow(prep$tuiles))) {
    tuile <- prep$tuiles[i, , drop = FALSE]
    grille <- aoi_grille(tuile)
    grilles <- grilles_lecture(grille, hauteur_bande, rf)
    dossier <- file.path(dossier_images, tuile$mgrs)
    m <- s1_manquantes(s1_rechercher(grille, debut_images, periode[2], p), grilles, dossier)
    nb <- nb + m$nb
    manquantes <- manquantes + m$manquantes
    cellules <- cellules + m$cellules
    utiles <- c(utiles, file.path(dossier, vapply(grilles, s1_nom_grille, character(1))))
  }
  tuiles <- list.dirs(dossier_images, recursive = FALSE)
  presentes <- unlist(lapply(tuiles, list.dirs, recursive = FALSE), use.names = FALSE)
  nom <- function(x) file.path(basename(dirname(x)), basename(x))
  list(
    nb_images = nb,
    nb_manquantes = manquantes,
    manquantes_max_mo = 4 * cellules / 1e6,
    place_mo = s1_octets(dossier_images) / 1e6,
    autres = {
      presentes <- as.character(presentes)
      presentes[!nom(presentes) %in% nom(utiles)]
    }
  )
}
