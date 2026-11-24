# Licencijos paprastai: kaip išleisti „Ingutę“ ir „LT ausis“ savo vardu

Šis aprašas skirtas Jums, Egle. Licencija — tai trumpas tekstas, kuris pasako kitiems, ką jie gali daryti su Jūsų programa ir jos kodu. Ją pasirenkate Jūs, nes programas leidžiate Jūs. Žemiau — ką rinktis, kodėl, ir ką konkrečiai padaryti. Tai ne teisinė konsultacija, o mūsų patirtis su ankstesnėmis nemokamomis programomis.

## Trumpai

- **„LT ausys“** — rekomenduojame **MIT** licenciją. Ji paprasčiausia ir niekam netrukdo, taip pat App Store.
- **„Ingutė“** — **GPL-3.0** licencija privaloma, nes viduje yra eSpeak NG, o jis platinamas pagal GPL-3.0.
- Abiem programoms: kalbos modeliai turi savo licencijas, ir jų reikalavimus reikia įvykdyti programos „Apie“ lange ir aprašyme. Tai nesudėtinga, žemiau parašyta kaip.

## 1. „LT ausys“ — MIT licencija

**Kodėl MIT.** Visos „LT ausų“ dalys leidžia laisvai naudoti: sherpa-onnx (Apache-2.0), ONNX Runtime ir ZIPFoundation (MIT), kalbos modelis Kmynas (CC BY 4.0). Nėra nė vienos dalies, kuri reikalautų GPL. MIT reiškia: kiekvienas gali naudoti, keisti ir platinti, tik turi išlaikyti autorystės eilutę. App Store su MIT problemų nėra.

**Ką padaryti.**
1. Projekto aplanke rasite failą `LICENSE.MIT.pavyzdys`. Jei sutinkate su MIT, pervadinkite jį į `LICENSE`.
2. Jame jau įrašyta pirmoji autorystės eilutė (mūsų). Po ja pridėkite savo: `Copyright (c) 2026 Eglė <Jūsų pavardė>`. Jūsų eilutė apima tai, ką patys pakeisite ar pridėsite.
3. README skiltyje „Licencijos“ pakeiskite sakinį „licencija dar nepasirinkta“ į „Programos kodas — MIT (žr. LICENSE)“.
4. Programoje lange „Apie“ jau yra modelio ir bibliotekų licencijos — palikite jas.

**Ką privaloma išlaikyti dėl modelio (Kmynas, CC BY 4.0).** Programoje (lange „Apie“) ir App Store aprašyme turi būti paminėta: Kmynas — Kristijono Jakubsono modelis `kmynas-parakeet-lt-v4`, sukurtas iš NVIDIA Parakeet, apmokytas LIEPA-3 garsyne; licencija CC BY 4.0. Visa tai programoje jau yra.

**Jei kada naudosite Upelį (balso komandoms).** Jo licencija OpenMDW-1.1: kartu su programa privaloma pateikti jo `LICENSE` ir `NOTICE` failus (jie yra aplanke su Upeliu) ir juos rodyti „Apie“ lange.

## 2. „Ingutė“ — GPL-3.0 licencija

**Kodėl GPL-3.0.** Ingutės tarimas remiasi eSpeak NG, kuris platinamas pagal GPL-3.0. GPL reikalauja, kad visa programa, kuri jį naudoja, būtų atviro kodo ir pagal tą pačią licenciją. Todėl „Ingutės“ projektas jau turi `LICENSE` failą su GPL-3.0 — nieko keisti nereikia.

**Ką padaryti.**
1. Savo GitHub'e paskelbkite visą projekto kodą (to GPL ir reikalauja) — taip ir planuojate.
2. Faile `LICENSE` nieko nekeiskite. Jei norite, README skiltyje „Autoriai“ pridėkite savo vardą kaip leidėjos.
3. Programoje turi būti visas balso licencijos tekstas `LICENSE-VOICE` (žr. 3 punktą).

**Apie App Store ir GPL — atvirai.** Apple App Store sąlygos ir GPL-3.0 tarpusavyje ne visai suderinamos: App Store prideda savo naudojimo sąlygas, o GPL draudžia pridėti papildomų apribojimų. Mūsų pačių parašytam kodui Robertas Jums duoda atskirą leidimą (žr. 4 punktą), todėl dėl jo kliūčių nėra. Bet eSpeak NG kodas — ne mūsų, ir už jo autorius leisti negalime. Kaip elgtis su tuo, sprendžiate Jūs. Dažniausi keliai:
- kai kurios App Store programos eSpeak NG naudoja ir platina savo kodą atvirai — tai praktika, bet ne visiškai be rizikos;
- galite paklausti pačių eSpeak NG prižiūrėtojų (GitHub `espeak-ng/espeak-ng`);
- „Ingutę“ galima platinti ir per TestFlight ar atvirą kodą — tada GPL klausimo nėra.

## 3. Balso licencija (abiem atvejais, kai naudojama Ingutė)

Ingutės balsas — pagal NewGenLTU Open RAIL-D 1.0 (failas `LICENSE-VOICE`). Ji leidžia naudoti nemokamai, taip pat komerciškai, bet reikalauja:
1. programoje pateikti visą `LICENSE-VOICE` tekstą (pavyzdžiui, lange „Apie“ — mygtukas „Balso licencija“);
2. programos naudojimo sąlygose įrašyti, kad Ingutės balsui galioja `LICENSE-VOICE` A priedo naudojimo apribojimai (App Store Connect leidžia pridėti savo licencinę sutartį; tinka ir sąlygos, rodomos pirmą kartą atidarius programą);
3. pažymėti, kad balsas sintetinis;
4. nurodyti kilmę ir atribucijas: Ingutė (`lt_LT-ingute-medium`), Robertas & Claude, išaugusi iš Reginutės; Reginutė (CC BY 4.0); LIEPA garsynas (Vilniaus universitetas su partneriais, CC BY 4.0); kirčių žodynas — LIEPA anotacijos ir Arūno Smaliuko g2p-lt-lexicon (CC BY 4.0).

Dalis to jau yra „Ingutės“ lange „Apie“ — pridėkite visą `LICENSE-VOICE` tekstą ir sąlygų punktą.

## 4. Roberto leidimas mūsų kodui

> Robertas Tarasevičius, kaip šiose programose („Ingutė“ ir „LT ausys“) Claude'o ir jo parašyto kodo autorių teisių turėtojas, leidžia Eglei (GitHub: egljarm) šias programas ir jų pakeistas versijas išleisti savo vardu — savo GitHub'e, per TestFlight ir App Store pagal Apple sąlygas — su jos pasirinkta licencija (rekomenduojama: „LT ausys“ — MIT; „Ingutė“ — GPL-3.0). Leidimas nemokamas ir neterminuotas. Prašome tik vieno: programas platinti nemokamai ir išlaikyti autorystės eilutes. Paminėti mus — Jūsų valia.

Šis leidimas papildo ankstesnį leidimą „Negrybauk“ programėlei ir nekeičia jo. Už svetimų dalių autorius (eSpeak NG, sherpa-onnx, ONNX Runtime, modelių autorius) leisti negalime — jų licencijas reikia vykdyti kaip parašyta aukščiau.

## 5. Kai leisite — trumpas sąrašas

1. „LT ausys“: `LICENSE.MIT.pavyzdys` → `LICENSE`, savo vardo eilutė.
2. „Ingutė“: `LICENSE` paliekate (GPL-3.0), programoje pridedate visą `LICENSE-VOICE` tekstą ir sąlygų punktą.
3. Abiem: „Apie“ lange — atribucijos (jau yra), App Store aprašyme — modelio autoriai.
4. App Store: kaina — nemokama; privatumas — „Data Not Collected“.
5. Pakeiskite `com.example` į savo identifikatorius (žr. README).
