#!/usr/bin/env python3
"""Ingutės modelyje įterpia garsų trukmių minimumą (2026-11-26).

Modelis kiekvienam fonemos id apskaičiuoja trukmę kadrais (w = exp(logw) · kaukė · length_scale)
ir ją suapvalina aukštyn (/Ceil). Čia tarp jų įterpiama Max(w, trukmiu_min): naujas įėjimas
„trukmiu_min“ [1, 1, id skaičius] — mažiausia kiekvieno id trukmė kadrais (0 — be ribos).
Numatytoji reikšmė (inicializatorius [1,1,1] = 0) nieko nekeičia, tad senas kodas veikia kaip anksčiau.
Taip pat Min(…, trukmiu_max): didžiausia trukmė kadrais (numatytoji 1e9 — be ribos; 2026-11-26,
dviguba r: pirmoji tik trumpai užkerta liežuvį).
Papildomas išėjimas „trukmes“ (suapvalintos trukmės) — tik matavimams.

Svoriai (.onnx.data) nekeičiami: perrašomas tik grafo failas.

Naudojimas: python3 Scripts/trukmiu_riba.py ORIGINALAS.onnx NAUJAS.onnx
"""
import sys

import onnx
from onnx import TensorProto, helper

saltinis, tikslas = sys.argv[1], sys.argv[2]
m = onnx.load(saltinis, load_external_data=False)
g = m.graph
if any(i.name == "trukmiu_min" for i in g.input):
    sys.exit("jau yra trukmiu_min")

ceil = next(n for n in g.node if n.op_type == "Ceil")
w = ceil.input[0]

g.initializer.append(helper.make_tensor("trukmiu_min", TensorProto.FLOAT, [1, 1, 1], [0.0]))
g.input.append(helper.make_tensor_value_info("trukmiu_min", TensorProto.FLOAT, [1, 1, None]))
g.initializer.append(helper.make_tensor("trukmiu_max", TensorProto.FLOAT, [1, 1, 1], [1e9]))
g.input.append(helper.make_tensor_value_info("trukmiu_max", TensorProto.FLOAT, [1, 1, None]))
mx = helper.make_node("Max", [w, "trukmiu_min"], ["/trukmes_su_riba"], name="/TrukmiuRiba")
mn = helper.make_node("Min", ["/trukmes_su_riba", "trukmiu_max"], ["/trukmes_su_ribomis"], name="/TrukmiuMaksimumas")
i = list(g.node).index(ceil)
g.node.insert(i, mn)
g.node.insert(i, mx)
ceil.input[0] = "/trukmes_su_ribomis"
g.output.append(helper.make_tensor_value_info(ceil.output[0], TensorProto.FLOAT, [1, 1, None]))
# (check_model reikalautų .data failo šalia šaltinio)
onnx.save(m, tikslas)
print("įrašyta", tikslas)
