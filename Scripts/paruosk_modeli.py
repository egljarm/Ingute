"""Paruošia Ingutės modelį iPhone'ui: parsisiunčia originalą iš Hugging Face ir svorius iškelia
į atskirą failą (`.onnx.data`), kurį ONNX Runtime atvaizduoja iš disko (mmap) — taip modelis
telpa į iPhone garso plėtinio atminties ribą. Garsas lieka bit į bitą toks pat.

Naudojimas:  python3 -m pip install onnx==1.23.2
             python3 Scripts/paruosk_modeli.py Modeliai
Robertas & Claude, 2026. GPL-3.0.
"""
import hashlib
import sys
import urllib.request
from pathlib import Path

import onnx

URL = "https://huggingface.co/RobertasTa/lt_LT-ingute-medium/resolve/main/"
ORIGINALAS = "31bdf1df5339e7da0e0f8c8e847e0f9e720bb732c0ffc7fb3d81970844b441d8"
REZULTATAS = {
    "lt_LT-ingute-medium.onnx": "a201ca51a24bce43201f42a3aa75dc22ad8ecfddef67c72548112417d8bdd283",
    "lt_LT-ingute-medium.onnx.data": "8f04a566e7feaa70b9e0e2ad65d3c47e16d1e521286751034ea52037961e7635",
}


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def main(kur):
    out = Path(kur)
    out.mkdir(parents=True, exist_ok=True)
    if all((out / f).exists() and sha(out / f) == s for f, s in REZULTATAS.items())             and (out / "lt_LT-ingute-medium.onnx.json").exists():
        print("Modelis jau paruoštas:", out)
        return
    tmp = out / "_originalas.onnx"
    print("Siunčiu originalą…", flush=True)
    urllib.request.urlretrieve(URL + "lt_LT-ingute-medium.onnx", tmp)
    if sha(tmp) != ORIGINALAS:
        sys.exit("Originalo sha256 nesutampa — failas ne tas.")
    urllib.request.urlretrieve(URL + "lt_LT-ingute-medium.onnx.json", out / "lt_LT-ingute-medium.onnx.json")
    m = onnx.load(str(tmp))
    onnx.save_model(m, str(out / "lt_LT-ingute-medium.onnx"), save_as_external_data=True,
                    all_tensors_to_one_file=True, location="lt_LT-ingute-medium.onnx.data", size_threshold=1024)
    tmp.unlink()
    for f, s in REZULTATAS.items():
        gauta = sha(out / f)
        print(f"{f}: {'OK' if gauta == s else 'NESUTAMPA ' + gauta}")
        if gauta != s:
            print("Pastaba: kita onnx versija gali kitaip išdėlioti failą; garsas vis tiek turėtų būti tas pats.")
    print("Paruošta:", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Modeliai")
