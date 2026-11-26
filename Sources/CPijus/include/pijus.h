// Pijaus Kasparaičio (LIEPA) kirčiuotojas Ingutei. Naudojama su autoriaus leidimu (2026-11-26).
#ifndef PIJUS_H
#define PIJUS_H
#ifdef __cplusplus
extern "C" {
#endif

/// Sukirčiuoja vieną žodį. `zodis` — DIDŽIOSIOMIS raidėmis, Windows-1257 koduotė, be tarpų.
/// Į `isvestis` įrašo žodį su kirčio ženklu po kirčiuotos raidės: ^ tvirtapradė, ~ tvirtagalė,
/// ` trumpinė (be ženklo — kirčio nerado). Grąžina ilgį arba < 0, jei klaida. Ne gijoms saugi.
int pijus_kirciuok(const char *zodis, char *isvestis, int ilgis);

#ifdef __cplusplus
}
#endif
#endif
