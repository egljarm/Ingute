#!/usr/bin/env python3
"""Ingutės modelį perkerpa į dvi dalis srautiniam skaitymui (2026-11-26).

* planas: tekstas → garsų planas z (/Mul_7_output_0, [1, kanalai, kadrai]) ir trukmės (/Ceil_output_0);
* banga:  z → garsas („output“), HiFi-GAN dekoderis (/dec/…).

Bangą galima gaminti dalimis (z langais) ir pirmą dalį leisti groti anksčiau.
Svoriai lieka tame pačiame .onnx.data faile: abi dalys rodo į jį, niekas nedubliuojama.

Plane yra ir trečias išėjimas — „žalios“ trukmės (/Mul_1_output_0, prieš trukmių ribas ir apvalinimą),
kad privatus žurnalas matytų, kiek kadrų modelis norėjo duoti pats (2026-11-27).

Naudojimas: python3 Scripts/skaidyk_modeli.py Modeliai/lt_LT-ingute-medium.onnx [--tik-planas]
(--tik-planas: neperrašyti bangos — ji gali būti jau suspausta į int8, žr. kvantuok_banga.py)
"""
import sys, os
import onnx
from onnx import utils

saltinis = sys.argv[1]
katalogas = os.path.dirname(saltinis)
m = onnx.load(saltinis, load_external_data=False)
z, trukmes, garsas = "/Mul_7_output_0", "/Ceil_output_0", "output"
riba = next((n for n in m.graph.node if n.name == "/TrukmiuRiba"), None)
zalios = riba.input[0] if riba is not None else None
tik_planas = "--tik-planas" in sys.argv
# z formos išvesti nepavyksta (dinaminės trukmės) — nurodome patys: kanalai iš pirmo dekoderio Conv svorio.
pirmas = next(n for n in m.graph.node if n.name.startswith("/dec/") and n.op_type == "Conv")
w = next(i for i in m.graph.initializer if i.name == pirmas.input[1])
m.graph.value_info.append(onnx.helper.make_tensor_value_info(z, onnx.TensorProto.FLOAT, [1, w.dims[1], "kadrai"]))
if zalios:
    m.graph.value_info.append(onnx.helper.make_tensor_value_info(zalios, onnx.TensorProto.FLOAT, [1, 1, "id"]))
e = utils.Extractor(m)
planas = e.extract_model(["input", "input_lengths", "scales"], [z, trukmes] + ([zalios] if zalios else []))
banga = e.extract_model([z], [garsas])
# perrašomi inicializatoriai (trukmiu_min/max) turi likti grafo įėjimais plane
for vardas in ("trukmiu_min", "trukmiu_max"):
    if any(i.name == vardas for i in m.graph.input) and not any(i.name == vardas for i in planas.graph.input):
        planas.graph.input.extend([i for i in m.graph.input if i.name == vardas])
for dalis, pav in ((planas, "planas"),) + (() if tik_planas else ((banga, "banga"),)):
    vardas = os.path.join(katalogas, f"lt_LT-ingute-medium.{pav}.onnx")
    onnx.save(dalis, vardas)
    isor = sum(1 for i in dalis.graph.initializer if i.data_location == 1)
    print("įrašyta", vardas, "mazgų", len(dalis.graph.node), "išorinių svorių", isor,
          "įėjimai", [i.name for i in dalis.graph.input], "išėjimai", [o.name for o in dalis.graph.output])
