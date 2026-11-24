# Ingutė — a Lithuanian voice for iPhone

Ingutė is a Lithuanian synthetic voice that this app installs on the iPhone as a **system voice**. It can be chosen for VoiceOver and Spoken Content, so the whole phone reads in Lithuanian: messages, apps, menus. Everything runs on the phone, offline: no text or audio leaves the device.

The app is free and must stay free — so that people can use it and enjoy it, and the world becomes a little bit nicer.

Lietuviškai: [README.md](README.md)

## How to use

1. Install the app "Ingutė" and open it once.
2. Settings → Accessibility → Spoken Content → Voices → Lithuanian → Ingutė.
3. For VoiceOver: Settings → Accessibility → VoiceOver → Speech → Voice → Ingutė.

## What is inside

- **App** (`App/`) — a screen to try the voice and instructions how to enable it.
- **Audio extension** (`Extension/`) — the system voice itself (`AVSpeechSynthesisProviderAudioUnit`, iOS 17+).
- **Swift package** (`Sources/`): `IngutesTarimas` (Lithuanian pronunciation: eSpeak NG — the same version Piper uses — plus Ingutė's stress dictionary with pitch accents, letter names and vocatives), `IngutesTekstas` (SSML cleanup, splitting into short chunks), `IngutesSinteze` (the voice model via ONNX Runtime), `IngutesBalsas` (all together: text → audio; usable in other apps too).

Why it fits into the audio extension: iOS gives such extensions very little memory. Ingutė's weights live in a separate file (`lt_LT-ingute-medium.onnx.data`) that ONNX Runtime maps straight from disk, so they do not count against the extension's memory limit; text is synthesised in short chunks (at most 100 phonemes). The sound is exactly that of the original Ingutė.

## How to build

A Mac with Xcode (16 or newer) and Python 3.

1. ONNX Runtime (the same iOS package sherpa-onnx uses): `sh Scripts/paruosk_onnxruntime.sh`
2. The voice model (downloaded from Hugging Face and prepared for iPhone): `python3 -m pip install onnx==1.23.2`, then `python3 Scripts/paruosk_modeli.py Modeliai`
3. Open `Ingute.xcodeproj` (or, after changing `project.yml`: `brew install xcodegen` and `xcodegen generate`).
4. Choose your developer team for both targets (`Ingute`, `IngutesBalsasExt`).
5. Replace `com.example` with your own identifier in `project.yml` and in `IngutesBalsas.sistemosBalsoID` (`Sources/IngutesBalsas/IngutesBalsas.swift`).
6. Run on a phone and follow "How to use".

## What was verified, what was not

Verified automatically (on Linux and Apple computers and in the iPhone Simulator):

- the Swift pronunciation equals the reference Python pronunciation at every step — 110 of 110 texts, including the eSpeak NG output;
- the voice rendered in Swift equals the original (difference more than 90 dB below the signal — inaudible);
- in the iPhone Simulator the whole path (text → Swift pronunciation → model) gives the reference phoneme IDs and the same audio; pronunciation plus model session take about 28 MB of memory;
- the app and the extension build for iPhone (unsigned) and for the Simulator.

Not verified: on a real iPhone — VoiceOver with Ingutė, the audio extension's memory limit on a real device, App Store review. The iPhone Simulator does not register third-party system voices, so that test is skipped there.

## Publishing

Please publish the app **free of charge**, under your own name and developer account. Before publishing: include the full `LICENSE-VOICE` text in the app; put the use restrictions from its Attachment A into the terms of use; state that the voice is synthetic; keep the attributions. App Store privacy: the app collects no data.

## Licences

A plain-language guide (in Lithuanian) on what to do when publishing — `LICENCIJOS_PAPRASTAI.md`.

- App code — GPL-3.0 (`LICENSE`). eSpeak NG — GPL-3.0 (`Sources/CEspeakNG/COPYING`).
- Voice — NewGenLTU Open RAIL-D 1.0 (`LICENSE-VOICE`); origin and attributions in `MODEL_CARD`: Ingutė (`lt_LT-ingute-medium`), Robertas & Claude, grown from Reginutė; Reginutė (CC BY 4.0); LIEPA corpus (Vilnius University and partners, CC BY 4.0).
- Stress dictionary — CC BY 4.0 (LIEPA annotation and Arūnas Smaliukas' g2p-lt-lexicon), see `Sources/IngutesTarimas/Data/ZODYNO_LICENSE` and `ZODYNO_SOURCE`.
- ONNX Runtime — MIT.

## Authors

Ingutė's voice, its pronunciation and this app were made by Robertas and Claude (Anthropic) and given to Eglė, so that iPhones speak Lithuanian too.
