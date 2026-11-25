"""Pagamina suspaustus (8 bitų) Ingutės modelio variantus — bandymui, kurį Eglė pasirenka ausimi.

  Modeliai/suspausta_garso_dalis/  — 8 bitais tik garso dalis (dec, HiFi-GAN); tarimas, ritmas,
                                     balso forma — originalūs. Mac'e ~16 % greičiau.
  Modeliai/suspausta_viskas/       — 8 bitais visos sąsūkos ir matricų daugybos. ~21 % greičiau,
                                     keičiasi ir garsų trukmės.

Statinis QDQ kvantavimas (ONNX Runtime), kalibruojama 40 auksinio testo sakinių. Svoriai —
atskirame `.onnx.data` faile, kaip originalo: ONNX Runtime juos atvaizduoja iš disko, ir į
garso plėtinio atminties ribą jie neįskaičiuojami.

Naudojimas:  python3 -m pip install onnx onnxruntime numpy
             python3 Scripts/suspausk_modeli.py
Robertas & Claude, 2026. GPL-3.0.
"""
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

import numpy as np
import onnx
from onnxruntime.quantization import CalibrationDataReader, QuantFormat, QuantType, quantize_static
from onnxruntime.quantization.shape_inference import quant_pre_process

SAKNIS = Path(__file__).resolve().parent.parent
MODELIAI = SAKNIS / "Modeliai"
VARDAS = "lt_LT-ingute-medium.onnx"
AUKSINIS = SAKNIS / "Tests/IngutesTarimasTests/Resources/auksinis_fonemu_testas.jsonl"


def ivestis(ids, ns=0.667, nw=0.8):
    return {"input": np.array([ids], dtype=np.int64), "input_lengths": np.array([len(ids)], dtype=np.int64),
            "scales": np.array([ns, 1.0, nw], dtype=np.float32)}


class Kalibracija(CalibrationDataReader):
    def __init__(self, idsai):
        self.it = iter([ivestis(i) for i in idsai])

    def get_next(self):
        return next(self.it, None)


def main():
    idsai = [json.loads(l)["sakiniai"][0]["ids"] for l in AUKSINIS.open(encoding="utf-8")][:40]
    with tempfile.TemporaryDirectory() as tmp:
        vienas = os.path.join(tmp, "fp32.onnx")
        onnx.save(onnx.load(str(MODELIAI / VARDAS)), vienas)      # su įkeltais svoriais
        pre = os.path.join(tmp, "pre.onnx")
        quant_pre_process(vienas, pre, skip_symbolic_shape=True)
        grafas = onnx.load(pre).graph
        garso_dalis = [n.name for n in grafas.node if n.name.startswith("/dec/") and n.op_type in ("Conv", "ConvTranspose")]
        variantai = {
            "suspausta_garso_dalis": dict(op_types_to_quantize=["Conv", "ConvTranspose"], nodes_to_quantize=garso_dalis),
            "suspausta_viskas": dict(op_types_to_quantize=["Conv", "MatMul", "ConvTranspose"]),
        }
        for katalogas, parametrai in variantai.items():
            laikinas = os.path.join(tmp, katalogas + ".onnx")
            quantize_static(pre, laikinas, Kalibracija(idsai), quant_format=QuantFormat.QDQ,
                            activation_type=QuantType.QUInt8, weight_type=QuantType.QInt8, per_channel=True, **parametrai)
            tikslas = MODELIAI / katalogas
            tikslas.mkdir(exist_ok=True)
            for senas in tikslas.glob(VARDAS + "*"):
                senas.unlink()
            onnx.save(onnx.load(laikinas), str(tikslas / VARDAS), save_as_external_data=True,
                      all_tensors_to_one_file=True, location=VARDAS + ".data", size_threshold=1024)
            shutil.copy(MODELIAI / (VARDAS.replace(".onnx", ".onnx.json")), tikslas / (VARDAS + ".json"))
            dydis = sum(f.stat().st_size for f in tikslas.iterdir()) // (1024 * 1024)
            print(f"{katalogas}: {dydis} MB")


if __name__ == "__main__":
    sys.exit(main())
