# Ingutė — lietuviškas balsas iPhone'ui

Ingutė yra lietuviškas sintetinis balsas, kurį ši programa įdiegia į iPhone kaip **sistemos balsą**. Jį galima pasirinkti VoiceOver'iui ir „Skaitomam turiniui“, ir tada lietuviškai skaito visas telefonas: žinutes, programas, meniu. Viskas vyksta telefone, be interneto: tekstas ir garsas niekur nesiunčiami.

Programa nemokama ir tokia turi likti — kad žmonės galėtų ja naudotis ir džiaugtis, o pasaulis taptų bent truputį gražesnis.

English: [README_EN.md](README_EN.md)

## Kaip naudotis

1. Įdiekite ir vieną kartą atidarykite programą „Ingutė“.
2. Nustatymai → Prieinamumas → Skaitomas turinys → Balsai → Lietuvių → Ingutė.
3. VoiceOver'iui: Nustatymai → Prieinamumas → VoiceOver → Kalbėjimas → Balsas → Ingutė.

Programoje galite įrašyti tekstą ir paspausti „Klausyti“, o „Klausyti sistemos balsu“ patikrina, ar Ingutė jau atsirado sistemos balsų sąraše.

## Kas viduje

- **Programa** (`App/`) — langas balsui išbandyti ir paaiškinimas, kaip jį įjungti.
- **Garso plėtinys** (`Extension/`) — pats sistemos balsas (`AVSpeechSynthesisProviderAudioUnit`, iOS 17+). Sistema jam paduoda tekstą, jis grąžina garsą gabalais.
- **Swift paketas** (`Sources/`):
  - `IngutesTarimas` — lietuviškas tarimas: eSpeak NG (ta pati versija, kurią naudoja Piper) ir Ingutės kirčių žodynas su priegaidėmis, raidžių vardais ir kreipiniais;
  - `IngutesTekstas` — SSML valymas ir skaidymas į trumpus gabalus;
  - `IngutesSinteze` — Ingutės modelis per ONNX Runtime;
  - `IngutesBalsas` — viskas kartu: tekstas → garsas. Jį galima įdėti ir į kitą programą.

### Kodėl Ingutė telpa į garso plėtinį

iPhone garso plėtiniui duoda labai mažai atminties. Ingutės svoriai laikomi atskirame faile (`lt_LT-ingute-medium.onnx.data`), kurį ONNX Runtime skaito tiesiai iš disko, todėl į plėtinio atminties ribą jie neįskaičiuojami. Tekstas sintezuojamas trumpais gabalais (ne daugiau kaip 100 fonemų). Garsas lieka lygiai toks pat kaip originalios Ingutės.

## Kaip susikompiliuoti

Reikia Mac'o su Xcode (16 ar naujesniu) ir Python 3.

1. ONNX Runtime (tas pats iOS paketas, kurį naudoja sherpa-onnx):
   `sh Scripts/paruosk_onnxruntime.sh`
2. Ingutės modelis (parsisiunčiamas iš Hugging Face ir paruošiamas iPhone'ui):
   `python3 -m pip install onnx==1.23.2`
   `python3 Scripts/paruosk_modeli.py Modeliai`
3. Atidarykite `Ingute.xcodeproj`. Jei jo nėra arba pakeitėte `project.yml`: `brew install xcodegen`, tada `xcodegen generate`.
4. Abiem taikiniams (`Ingute` ir `IngutesBalsasExt`) pasirinkite savo kūrėjo komandą (Signing & Capabilities).
5. Pakeiskite `com.example` į savo identifikatorių: `project.yml` (bundleIdPrefix ir PRODUCT_BUNDLE_IDENTIFIER) ir `IngutesBalsas.sistemosBalsoID` faile `Sources/IngutesBalsas/IngutesBalsas.swift`.
6. Paleiskite telefone ir atlikite žingsnius iš skyriaus „Kaip naudotis“.

## Kas patikrinta, o kas ne

Patikrinta automatiškai (Linux ir Apple kompiuteriuose, iPhone simuliatoriuje):

- tarimas Swift'e sutampa su etaloniniu Python tarimu visuose žingsniuose — 110 tekstų iš 110, įskaitant eSpeak NG rezultatą;
- Ingutės garsas Swift'e sutampa su originaliu (skirtumas daugiau nei 90 dB žemiau signalo — negirdimas);
- programa ir plėtinys susikompiliuoja iPhone'ui (be parašo) ir simuliatoriui;
- iPhone simuliatoriuje visas kelias (tekstas → tarimas Swift'e → modelis) duoda tuos pačius fonemų skaičius kaip etalonas ir tą patį garsą;
- tarimas su žodynu ir modelio sesija kartu užima apie 28 MB atminties (modelio svoriai skaitomi iš disko);
- sistemos balso registracijos iPhone simuliatorius nepalaiko — tai patikrinama tik tikrame telefone.

Nepatikrinta: tikrame iPhone'e — VoiceOver su Ingute, garso plėtinio atminties riba tikrame telefone ir App Store. Programoje rašoma `os_proc_available_memory()` nebuvo naudota; jei plėtinį nutraukia, pirmiausia mažinkite gabalo ilgį (`maksID`).

## Išleidimas

Programą prašome leisti **nemokamai**, savo vardu ir savo kūrėjo paskyra. Prieš leidžiant:

- programoje turi būti visas `LICENSE-VOICE` tekstas („Apie“ lange yra santrauka — pridėkite ir visą tekstą);
- naudojimo sąlygose — `LICENSE-VOICE` A priedo naudojimo apribojimai;
- pažymėta, kad balsas sintetinis;
- atribucijos (žr. „Licencijos“).

App Store privatumo deklaracijoje: programa jokių duomenų nerenka.

## Licencijos

Paprastas paaiškinimas, ką ir kaip įvykdyti leidžiant, — `LICENCIJOS_PAPRASTAI.md`.

- Programos kodas — GPL-3.0 (`LICENSE`). eSpeak NG — GPL-3.0 (`Sources/CEspeakNG/COPYING`).
- Balsas — NewGenLTU Open RAIL-D 1.0 (`LICENSE-VOICE`); kilmė ir atribucijos — `MODEL_CARD`: Ingutė (`lt_LT-ingute-medium`), Robertas & Claude, išaugusi iš Reginutės; Reginutė (CC BY 4.0); LIEPA garsynas (Vilniaus universitetas su partneriais, CC BY 4.0).
- Kirčių žodynas — CC BY 4.0 (LIEPA anotacijos ir Arūno Smaliuko g2p-lt-lexicon), `Sources/IngutesTarimas/Data/ZODYNO_LICENSE` ir `ZODYNO_SOURCE`.
- ONNX Runtime — MIT.

## Autoriai

Ingutės balsą, tarimą ir šią programą sukūrė Robertas ir Claude (Anthropic), ir dovanojo Eglei, kad lietuviškai kalbėtų ir iPhone'ai.
