#!/usr/bin/env python3
"""Ingutės bangos dalį (HiFi-GAN dekoderį) suspaudžia į int8 (2026-11-26, Eglė: Bandymai/int8_B).

QDQ, svoriai int8 kiekvienam kanalui, aktyvacijos uint8, kalibravimas „Percentile“ 64 kadrų langais.
Tik Conv; pirmas (conv_pre) ir paskutinis (conv_post) sluoksniai palikti float. ConvTranspose — float.
Pamatuota: banga 1,73 karto greitesnė, skirtumas nuo float ~25 dB SNR, failas 4,8 MB (svoriai viduje).

Kalibravimo z: realūs plano rezultatai iš teksto (work/kalibracija/z: N.f32 ir formos.tsv: N, kanalai, kadrai).
Reikia: pip install onnxruntime onnx numpy.

Naudojimas: python3 Scripts/kvantuok_banga.py FLOAT_BANGA.onnx KALIBRACIJOS_KATALOGAS IŠVESTIS.onnx
"""
import sys
import numpy as np
import onnx
from onnxruntime.quantization import (CalibrationDataReader, CalibrationMethod, QuantFormat, QuantType,
                                      quantize_static)

banga, kat, isvestis = sys.argv[1], sys.argv[2], sys.argv[3]
formos = [l.split("\t") for l in open(f"{kat}/formos.tsv").read().split("\n") if l]
langai = []
for i in range(0, len(formos), 2):
    n, c, k = map(int, formos[i])
    x = np.fromfile(f"{kat}/{n}.f32", dtype=np.float32).reshape(1, c, k)
    for a in range(0, k - 64 + 1, 48):
        langai.append(np.ascontiguousarray(x[:, :, a:a + 64]))

class Skaitytuvas(CalibrationDataReader):
    def __init__(self): self.i = iter(langai)
    def get_next(self):
        x = next(self.i, None)
        return None if x is None else {"/Mul_7_output_0": x}

laikinas = isvestis + ".f32.onnx"
onnx.save(onnx.load(banga), laikinas)   # svoriai į vidų (iš .onnx.data)
quantize_static(laikinas, isvestis, Skaitytuvas(), quant_format=QuantFormat.QDQ,
                activation_type=QuantType.QUInt8, weight_type=QuantType.QInt8, per_channel=True,
                op_types_to_quantize=["Conv"], calibrate_method=CalibrationMethod.Percentile,
                nodes_to_exclude=["/dec/conv_pre/Conv", "/dec/conv_post/Conv"])
print("įrašyta", isvestis)
