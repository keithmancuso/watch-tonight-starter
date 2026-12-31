"""Narration: one WAV per line of a script JSON (Kokoro, local, free). Writes <outdir>/timed.json with durations.
Usage: .cache/venv/bin/python tts.py script.json outdir"""
import json,os,sys,soundfile as sf,numpy as np
from kokoro_onnx import Kokoro
spec=json.load(open(sys.argv[1])); out=sys.argv[2]
C=os.path.join(os.path.dirname(os.path.abspath(__file__)),".cache")
os.makedirs(out,exist_ok=True)
k=Kokoro(os.path.join(C,"kokoro.onnx"),os.path.join(C,"voices.bin"))
for si,sc in enumerate(spec["scenes"]):
  for li,l in enumerate(sc["lines"]):
    s,sr=k.create(l["say"],voice=spec.get("voice","am_michael"),speed=spec.get("speed",1.0),lang="en-us")
    # trim silence
    a=np.abs(s); idx=np.where(a>0.01)[0]; s=s[max(idx[0]-800,0):idx[-1]+2400]
    p=os.path.abspath(f"{out}/s{si}_{li}.wav"); sf.write(p,s,sr); l["audio"]=p; l["dur"]=round(len(s)/sr,3)
    print(sc["id"],li,l["dur"])
json.dump(spec,open(f"{out}/timed.json","w"),indent=1)
