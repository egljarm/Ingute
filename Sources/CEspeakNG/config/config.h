/* Hand-written replacement for espeak-ng's CMake-generated config.h
 * (src/libespeak-ng/config.h.in at espeak-ng commit 724808c, 2026-04-06).
 *
 * The options match piper-tts 1.8.0's espeak-ng build (piper1-gpl v1.8.0
 * CMakeLists.txt): USE_ASYNC, USE_MBROLA, USE_LIBSONIC, USE_LIBPCAUDIO,
 * USE_KLATT and USE_SPEECHPLAYER all OFF. Only text -> phonemes is needed,
 * so no audio, threading or external library is configured.
 *
 * The HAVE_* values are those CMake's checks give on Linux and Apple
 * platforms (mkstemp and iswblank exist; optreset, nbtool_config.h and
 * sys/endian.h do not).
 */
#define HAVE_MKSTEMP 1
#define HAVE_NBTOOL_CONFIG_H 0
#define HAVE_DECL_OPTRESET 0
#define HAVE_SYS_ENDIAN_H 0
#define HAVE_ISWBLANK 1

#define USE_ASYNC 0
#define USE_KLATT 0
#define USE_LIBPCAUDIO 0
#define USE_LIBSONIC 0
#define USE_MBROLA 0
#define USE_SPEECHPLAYER 0

#define PACKAGE_VERSION "1.52.0.1"
