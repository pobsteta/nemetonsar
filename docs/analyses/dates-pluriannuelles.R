# Mission 427 : quelle règle date la bonne année sur une série de plusieurs
# années ? Séries simulées, coupe à date connue. Paramètres de bruit
# provisoires, non sourcés. Lancer : Rscript docs/analyses/dates-pluriannuelles.R
SEUIL <- -3.45; XA <- 3L; XB <- 5L
lin <- function(db) 10^(db / 10)
db <- function(x) 10 * log10(x)

CAS <- list(base = list(), repousse_forte = list(repousse = 1.2),
            secheresses = list(long = 2L), signal_faible = list(chute = c(2.8, 4), bruit = 1.5),
            tout = list(repousse = 1.2, long = 2L, chute = c(2.8, 4), bruit = 1.5))
simuler <- function(annees, norb, npix = 60L, repousse = 0.25, long = 0L,
                    chute = c(3.5, 6), bruit = 1.1, saison = 0, six = 0,
                    deux = 0) {
  t0 <- as.Date("2018-01-01"); fin <- as.Date(sprintf("%d-12-31", 2018 + annees))
  coupe <- sample(seq(as.Date("2019-03-01"), fin - 90, by = 1), 1)
  chute <- runif(1, chute[1], chute[2])           # dB, propre à l'objet
  # creux passagers (gel, sol sec), communs aux orbites : 1,5 par an
  nc <- rpois(1, 1.5 * (annees + 1))
  c0 <- t0 + sample(as.integer(fin - t0), nc); duree <- sample(5:30, nc, TRUE)
  prof <- runif(nc, 1, 4)
  # sécheresses : creux de 3 à 6 mois
  c0 <- c(c0, t0 + sample(as.integer(fin - t0), long)); duree <- c(duree, sample(90:180, long, TRUE))
  prof <- c(prof, runif(long, 1.5, 3)); nc <- nc + long
  chute_pix <- chute + rnorm(npix, 0, 0.8)
  lapply(seq_len(norb), function(o) {
    d <- seq(t0 + (o - 1) * floor(12 / norb), fin, by = 12)
    # pas de 6 jours les `six` derniers jours
    if (six > 0) d <- sort(c(d, d[d > fin - six & d + 6 <= fin] + 6))
    commun <- rnorm(length(d), 0, 0.6)
    for (i in seq_len(nc)) {
      dans <- d >= c0[i] & d < c0[i] + duree[i]
      commun[dans] <- commun[dans] - prof[i]
    }
    commun <- commun + saison * cos(2 * pi * (as.numeric(format(d, "%j")) - 20) / 365)
    age <- pmax(as.numeric(d - coupe) / 365.25, 0)
    marche <- if (deux > 0) (as.numeric(d >= coupe) + as.numeric(d >= coupe + deux)) / 2
              else as.numeric(d >= coupe)
    s <- -outer(chute_pix, marche) +
      rep(1, npix) %o% (commun + pmin(repousse * age, chute)) +  # repousse (dB par an)
      matrix(rnorm(npix * length(d), 0, bruit), npix)
    list(d = d, x = lin(-13 + s))
  }) -> orb
  list(orb = orb, coupe = coupe)
}

# Pour une orbite : ratios de détection (xb = Inf) et de datation (xb = 5),
# et « tenue » (moyenne des N images suivant k sur Mb).
ratios <- function(o, debut = as.Date("2019-01-01"), tenue = c(15L, 30L)) {
  x <- o$x; n <- ncol(x); np <- nrow(x)
  cs <- cbind(0, t(apply(x, 1, cumsum)))
  moy <- function(a, b) (cs[, b + 1L] - cs[, a]) / (b - a + 1L)
  k <- which(o$d >= debut - 12)
  k <- k[k + XA <= n]
  det <- dat <- matrix(NA_real_, np, length(k))
  ten <- lapply(tenue, function(N) det)
  # rupture : ajustement d'une marche sur la série en dB
  y <- db(x); cy <- cbind(0, t(apply(y, 1, cumsum)))
  gain <- gain_lin <- det
  cx <- cs
  fen <- list(det, det)
  for (j in seq_along(k)) {
    i <- k[j]
    apres <- moy(i + 1L, i + XA)
    mb <- moy(max(1L, i - XB + 1L), i)
    det[, j] <- db(apres / moy(1L, i))
    dat[, j] <- db(apres / mb)
    for (u in seq_along(tenue)) ten[[u]][, j] <- db(moy(i + 1L, min(n, i + tenue[u])) / mb)
    d1 <- cy[, i + 1L] / i; d2 <- (cy[, n + 1L] - cy[, i + 1L]) / (n - i)
    gain[, j] <- ifelse(d2 < d1, (d1 - d2)^2 * i * (n - i) / n, 0)
    l1 <- cx[, i + 1L] / i; l2 <- (cx[, n + 1L] - cx[, i + 1L]) / (n - i)
    gain_lin[, j] <- ifelse(l2 < l1, (l1 - l2)^2 * i * (n - i) / n, 0)
    for (u in 1:2) {                  # ratio à longues fenêtres égales (15, 30)
      N <- c(15L, 30L)[u]
      fen[[u]][, j] <- db(moy(i + 1L, min(n, i + N)) / moy(max(1L, i - N + 1L), i))
    }
  }
  list(gain_lin = gain_lin, fen = fen, date = as.integer(o$d[k + 1L]), det = det, dat = dat, ten = ten, gain = gain)
}

premier <- function(m) { r <- max.col(m, ties.method = "first"); r[!m[cbind(seq_along(r), r)]] <- NA; r }

dater <- function(R) {
  np <- nrow(R[[1]]$det)
  ligne <- seq_len(np)
  mindet <- sapply(R, function(r) apply(r$det, 1, min))
  orb <- max.col(-mindet, ties.method = "first")
  par_orbite <- function(f) sapply(R, f)
  retenue <- function(m) m[cbind(ligne, orb)]
  d_det <- retenue(par_orbite(function(r) r$date[max.col(-r$det, ties.method = "first")]))
  d_min <- retenue(par_orbite(function(r) r$date[max.col(-r$dat, ties.method = "first")]))
  premiere <- function(cond) {
    m <- par_orbite(function(r) r$date[premier(cond(r))])
    v <- apply(m, 1, function(z) if (all(is.na(z))) NA else min(z, na.rm = TRUE))
    ifelse(is.na(v), d_min, v)
  }
  sous <- function(r) r$dat <= SEUIL
  proche <- premiere(function(r) {
    ecart <- outer(d_det, r$date, "-")          # pixel x date
    sous(r) & ecart <= 90 & ecart >= -24
  })
  rupture <- retenue(par_orbite(function(r) r$date[max.col(r$gain, ties.method = "first")]))
  meilleur <- function(score) {       # orbite et date au plus fort score
    v <- par_orbite(function(r) apply(score(r), 1, max))
    o <- max.col(v, ties.method = "first")
    par_orbite(function(r) r$date[max.col(score(r), ties.method = "first")])[cbind(ligne, o)]
  }
  list(
    detecte = mindet[cbind(ligne, orb)] <= SEUIL,
    dates = list(
      actuelle = premiere(sous),
      minimum_datation = d_min,
      minimum_detection = d_det,
      tient_15 = premiere(function(r) sous(r) & r$ten[[1]] <= SEUIL / 2),
      tient_30 = premiere(function(r) sous(r) & r$ten[[2]] <= SEUIL / 2),
      pres_rupture = proche,
      marche = rupture,
      marche_lineaire = retenue(par_orbite(function(r) r$date[max.col(r$gain_lin, ties.method = "first")])),
      marche_meilleure_orbite = meilleur(function(r) r$gain),
      fenetre_15 = meilleur(function(r) -r$fen[[1]]),
      fenetre_30 = meilleur(function(r) -r$fen[[2]])
    )
  )
}

an <- function(d) as.integer(format(as.Date(d, origin = "1970-01-01"), "%Y"))
mediane <- function(d) sort(d)[(length(d) + 1L) %/% 2L]
mode_an <- function(d) {
  t <- table(an(d)); a <- as.integer(names(t)[which.max(t)])
  mediane(d[an(d) == a])
}

mesurer <- function(annees, norb, nobj, cas = list()) {
  res <- lapply(seq_len(nobj), function(i) {
    s <- do.call(simuler, c(list(annees, norb), cas))
    D <- dater(lapply(s$orb, ratios))
    coupe <- as.integer(s$coupe)
    do.call(rbind, lapply(names(D$dates), function(n) {
      d <- D$dates[[n]][D$detecte]
      om <- mediane(d); oa <- mode_an(d)
      data.frame(regle = n,
                 pix_an = mean(an(d) == an(coupe)), pix_60j = mean(abs(d - coupe) <= 60),
                 obj_an_med = an(om) == an(coupe), obj_an_mode = an(oa) == an(coupe),
                 obj_60j_mode = abs(oa - coupe) <= 60,
                 part1an = mean(abs(d - oa) <= 365),
                 juste = abs(oa - coupe) <= 182)
    }))
  })
  do.call(rbind, res)
}

set.seed(427)
NOBJ <- as.integer(Sys.getenv("NOBJ", "60"))
cols <- c("pix_an", "pix_60j", "obj_an_med", "obj_an_mode", "obj_60j_mode")
options(width = 130)
tout <- NULL
for (cas in names(CAS)) for (annees in c(2, 4, 8)) for (norb in 2:4) {
  r <- mesurer(annees, norb, NOBJ, CAS[[cas]])
  r$annees <- annees; r$norb <- norb; r$cas <- cas
  tout <- rbind(tout, r)
}
for (x in c("pix_an", "pix_60j", "obj_an_mode")) {
  cat("\n", x, " (%)\n", sep = "")
  print(round(100 * tapply(tout[[x]], list(tout$regle, paste(tout$cas, tout$annees)), mean)))
}
base <- tout[tout$cas == "base", ]
a <- aggregate(base[cols], base[c("regle", "annees")], mean); a[cols] <- round(100 * a[cols])
print(a[order(a$regle, a$annees), ], row.names = FALSE)
# part des pixels à moins d'un an de la date retenue : dit-elle les dates fausses ?
for (n in unique(tout$regle)) {
  t1 <- tout[tout$regle == n, ]
  k <- cut(t1$part1an, c(-1, .5, .66, .8, 1))
  cat(n, ": objets justes (+-182 j) par classe de part :",
      paste(levels(k), round(100 * tapply(t1$juste, k, mean)), table(k), collapse = " | "), "\n")
}

# Le code du paquet (fenêtre en jours) : saison, passage à 6 jours, deux passes.
pkgload::load_all(".", quiet = TRUE)
CAS2 <- list(base = list(), saison = list(saison = 1),
             saison_6j = list(saison = 1, six = 182),
             deux_passes = list(saison = 1, six = 182, deux = 270))
essai <- function(annees, norb, cas, nobj) do.call(rbind, lapply(seq_len(nobj), function(i) {
  s <- do.call(simuler, c(list(annees, norb, npix = 40L), cas))
  do.call(rbind, lapply(c("premiere_sous_seuil", "rupture"), function(regle) {
    p <- parametres_sufosat(regle_date = regle)
    r <- rcr_combine_orbites(lapply(s$orb, function(o)
      rcr_compute(array(o$x, c(nrow(o$x), 1L, ncol(o$x))), o$d, p)), p)
    d <- as.numeric(yyddd_vers_date(r$date_min[which(r$ratio_min_db <= SEUIL)]))
    c1 <- as.numeric(s$coupe); oa <- mode_an(d)
    data.frame(regle = regle, pix_an = mean(an(d) == an(c1)),
               premiere = mean(abs(d - c1) <= 60), seconde = mean(abs(d - c1 - 270) <= 60),
               obj_an = an(oa) == an(c1), part = mean(abs(d - oa) <= 365),
               juste = abs(oa - c1) <= 182)
  }))
}))
set.seed(4271)
t2 <- NULL
for (cas in names(CAS2)) for (annees in c(2, 4, 8)) for (norb in 2:3) {
  r <- essai(annees, norb, CAS2[[cas]], as.integer(Sys.getenv("NOBJ2", "12")))
  r$cas <- cas; r$annees <- annees
  t2 <- rbind(t2, r)
}
for (x in c("pix_an", "premiere", "seconde", "obj_an")) {
  cat("\n", x, " (%)\n", sep = "")
  print(round(100 * tapply(t2[[x]], list(t2$regle, paste(t2$cas, t2$annees)), mean)))
}
t3 <- t2[t2$regle == "rupture", ]
k <- cut(t3$part, c(-1, .66, .8, 1))
cat("rupture, objets justes par classe de part :",
    paste(levels(k), round(100 * tapply(t3$juste, k, mean)), table(k), collapse = " | "), "\n")
