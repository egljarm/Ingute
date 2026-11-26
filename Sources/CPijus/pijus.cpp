// Ingutės apvalkalas Pijaus Kasparaičio kirčiuotojui (transcrLUSS.cpp: KircTranskr).
#include <cstring>
#include "include/pijus.h"
#include "transcrLUSS.h"

extern "C" int pijus_kirciuok(const char *zodis, char *isvestis, int ilgis) {
    size_t n = strlen(zodis);
    if (n == 0 || n >= 100 || ilgis < 3 * 100) return -1;
    char eil[500];
    memcpy(eil, zodis, n + 1);
    return KircTranskr(eil, isvestis, ilgis, 1155);   // visos 1155 automatinės taisyklės
}
