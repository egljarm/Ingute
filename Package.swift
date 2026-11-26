// swift-tools-version:5.9
//
// Ingutė iOS — lietuviškas balsas iPhone'ui. Robertas & Claude, 2026. GPL-3.0.
//
//  IngutesTarimas  — Ingutės tarimas: tikslus phonemize_lithuanian.py perkėlimas į Swift ant to paties
//                    eSpeak NG, kurį naudoja piper-tts 1.8.0 (commit 724808c, Sources/CEspeakNG; GPL-3.0).
//  IngutesTekstas  — SSML valymas ir skaidymas į trumpus gabalus (garso plėtinio atminčiai).
//  IngutesSinteze  — Ingutės modelis per ONNX Runtime C API (svoriai atskirame faile, mmap).
//  IngutesBalsas   — viskas kartu: tekstas → garsas. Naudoja programa ir garso plėtinys.
//
// Prieš kompiliuojant Apple platformoms: sh Scripts/paruosk_onnxruntime.sh ir
// python3 Scripts/paruosk_modeli.py Modeliai (žr. README).
import PackageDescription

var products: [Product] = [
    .library(name: "IngutesTarimas", targets: ["IngutesTarimas"]),
    .library(name: "IngutesTekstas", targets: ["IngutesTekstas"]),
]

var targets: [Target] = [
    // espeak-ng core (libespeak-ng + ucd-tools) exactly as piper-tts 1.8.0
    // builds it: no async, mbrola, sonic, pcaudio, klatt or speech-player.
    .target(
        name: "CEspeakNG",
        path: "Sources/CEspeakNG",
        exclude: ["COPYING", "ucd-tools/COPYING.UCD"],
        sources: ["libespeak-ng", "ucd-tools/src"],
        publicHeadersPath: "include",
        cSettings: [
            .headerSearchPath("config"),
            .headerSearchPath("compat"),
            .headerSearchPath("libespeak-ng"),
            .headerSearchPath("ucd-tools/src/include"),
            .define("LIBESPEAK_NG_EXPORT", to: "1"),
            .define("_FILE_OFFSET_BITS", to: "64"),
            // espeak-ng keeps the data path in a fixed buffer: PATH_MAX on
            // Linux, but only 160 bytes on Apple platforms, too short for
            // an app bundle path. Use the Linux size everywhere.
            .define("N_PATH_HOME", to: "4096"),
        ],
        linkerSettings: [
            .linkedLibrary("m", .when(platforms: [.linux])),
        ]
    ),
    // Pijaus Kasparaičio (LIEPA) kirčiuotojas nežinomiems žodžiams; su autoriaus leidimu (Sources/CPijus/LEIDIMAS.md).
    .target(
        name: "CPijus",
        path: "Sources/CPijus",
        exclude: ["LEIDIMAS.md"],
        publicHeadersPath: "include"
    ),
    .target(
        name: "IngutesTarimas",
        dependencies: ["CEspeakNG", "CPijus"],
        path: "Sources/IngutesTarimas",
        resources: [.copy("Data")]
    ),
    .target(name: "IngutesTekstas"),
    .testTarget(
        name: "IngutesTarimasTests",
        dependencies: ["IngutesTarimas"],
        path: "Tests/IngutesTarimasTests",
        resources: [.copy("Resources")]
    ),
    .testTarget(name: "IngutesTekstasTests", dependencies: ["IngutesTekstas"]),
]

#if !os(Linux)
// ONNX Runtime (statinis iOS/macOS paketas) — tik Apple platformoms.
products += [
    .library(name: "IngutesSinteze", targets: ["IngutesSinteze"]),
    .library(name: "IngutesBalsas", targets: ["IngutesBalsas"]),
]
targets += [
    .binaryTarget(name: "onnxruntime", path: "Frameworks/onnxruntime.xcframework"),
    .target(
        name: "COnnxRuntime",
        dependencies: ["onnxruntime"],
        linkerSettings: [
            .linkedLibrary("c++"),
            .linkedFramework("Foundation"),
            .linkedFramework("CoreML"),
        ]
    ),
    .target(name: "IngutesSinteze", dependencies: ["IngutesTekstas", "COnnxRuntime"]),
    .target(name: "IngutesBalsas", dependencies: ["IngutesTarimas", "IngutesTekstas", "IngutesSinteze"]),
    .testTarget(name: "IngutesSintezeTests", dependencies: ["IngutesSinteze"], resources: [.copy("Resources")]),
    .testTarget(name: "IngutesBalsasTests", dependencies: ["IngutesBalsas"]),
]
#endif

let package = Package(
    name: "Ingute",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: products,
    targets: targets
)
