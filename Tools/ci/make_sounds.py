#!/usr/bin/env python3
"""CI: turns the pets' sounds (WAV from `PetPreviews --sounds`) into .m4a to
listen to anywhere, and checks the notification files (CAF µLaw) with Apple's
own tools: afinfo reads the format, afconvert decodes them back and the result
is compared with the original (signal-to-noise ratio).

    python3 Tools/ci/make_sounds.py build/sound-wav build/previews/sounds
"""
import math
import os
import struct
import subprocess
import sys
import wave

CUE_NAMES = {
    "call": "verso", "purr": "fusa o ronfo", "yawn": "sbadiglio", "giggle": "risatina", "sneeze": "starnutino",
    "nom": "nom nom", "whistle": "fischiettio", "heart": "cuoricino", "snort": "sbuffi", "babble": "vocina",
}


def m4a(src, dst):
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", src, dst], check=True,
                   capture_output=True)


def samples(path):
    with wave.open(path) as w:
        raw = w.readframes(w.getnframes())
    return struct.unpack("<%dh" % (len(raw) // 2), raw)


def snr(reference, decoded):
    n = min(len(reference), len(decoded))
    signal = sum(x * x for x in reference[:n])
    error = sum((a - b) ** 2 for a, b in zip(reference[:n], decoded[:n]))
    return 10 * math.log10(signal / max(error, 1))


def main(src, out):
    os.makedirs(os.path.join(out, "each"), exist_ok=True)
    rows = [line.rstrip("\n").split("\t") for line in open(os.path.join(src, "index.tsv"))][1:]
    lines = ["# Isolina: i suoni dei pet", "",
             "Sintetizzati dalla CI con lo stesso codice dell'app (`PetSynth`): nessun campione audio.",
             "Ogni file `<pet>.m4a` contiene tutti i suoni del pet, in quest'ordine; i singoli suoni sono in `each/`.", "",
             "| pet | voce (Hz) | velocità | suoni, in ordine |", "|---|---|---|---|"]
    failures = 0
    for pet_id, name, pitch, speed, snorty, cues in rows:
        m4a(os.path.join(src, pet_id + ".wav"), os.path.join(out, pet_id + ".m4a"))
        links = []
        for cue in cues.split():
            m4a(os.path.join(src, "each", "%s-%s.wav" % (pet_id, cue)), os.path.join(out, "each", "%s-%s.m4a" % (pet_id, cue)))
            links.append("[%s](each/%s-%s.m4a)" % (CUE_NAMES.get(cue, cue), pet_id, cue))
        lines.append("| [%s](%s.m4a) | %s | %s | %s |" % (name, pet_id, pitch, speed, ", ".join(links)))
    lines += ["", "## File per notifiche e avvisi (CAF µLaw, 16 kHz)", "",
              "Decodificati da `afconvert` (Apple) e confrontati con l'originale.", "",
              "| pet | byte | formato (afinfo) | SNR dB |", "|---|---|---|---|"]
    caf_dir = os.path.join(src, "caf")
    for pet_id, *_ in rows:
        caf = os.path.join(caf_dir, pet_id + "-call.caf")
        info = subprocess.run(["afinfo", caf], capture_output=True, text=True).stdout
        fmt = next((l.split(":", 1)[1].strip() for l in info.splitlines() if "Data format" in l), "?")
        decoded = os.path.join(caf_dir, pet_id + "-call.decoded.wav")
        result = subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16", caf, decoded], capture_output=True, text=True)
        ratio = snr(samples(os.path.join(caf_dir, pet_id + "-call.wav")), samples(decoded)) if result.returncode == 0 else -1
        ok = "ulaw" in fmt.lower()
        if not ok or ratio < 30:
            failures += 1
        lines.append("| %s | %d | %s | %.1f%s |" % (pet_id, os.path.getsize(caf), fmt, ratio, "" if ok and ratio >= 30 else " ✘"))
    lines += ["", "Esito: %s" % ("OK" if failures == 0 else "%d file non validi" % failures)]
    open(os.path.join(out, "README.md"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines[-20:]))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
