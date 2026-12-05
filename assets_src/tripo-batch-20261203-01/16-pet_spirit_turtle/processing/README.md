# Reproduce Xuanjia Spirit Turtle

Raw Tripo Other quadruped export:33bones, original `preset:quadruped:walk` preserved unchanged. Raw SHA-256 `2768e077bd3fc356436ae57b578a2ee19a4d43046b966ae8221b3b6fc3b50999`. No paid animation calls were made.

Dependencies: Python3.11, NumPy, SciPy, Pillow; Matplotlib is needed only for `turtle_gait_qa.py` plots. Godot4.6.1 Compatibility renders the supplied QA scripts.

From this asset directory:

```sh
python3 processing/reproduce.py
```

The reproducer copies raw input into a temporarydirectory, runs the archived `author_turtle_ik.py`, asserts byte identity with the verified candidate and copies the verified bytes to `pet_spirit_turtle.glb`. Expected finalSHA-256 `32c41aeee573fbaa6e6b40c34e7fc0c7ea90245800de74a5908a233b36df9844`. This exact replay was executed successfully.

Direct authoring command:

```sh
python3 processing/author_turtle_ik.py pet_spirit_turtle_rigged_raw.glb pet_spirit_turtle_candidate.glb
```

Final clips:idle4.0s,slowwalk2.6s,briskcrawl(run)1.3s. Both locomotion clips use independent spatial sole targets + analytic2linkIK, fourbeat phases,slowwalk82%plannedstance/60%stridefactor,fastcrawl72%plannedstance/fullstride. The difference is spatialstride,stance/swingtime,clearance and lowbody posture, not only playback speed. No aerialphase. Body/root/spine posture is fixed to retain shell rigidity; small head/tail motion is independent. Original mesh,skinweights,33bone skeleton,UVs,embedded4KPBR and originalAIGC metadata are retained.

The generic sourcewalk's2.5833s contains~3strides; detectedsingleperiod0.8667s was used only to inspect sourcecharacteristics. Originalsourcecurve was not retained as finalslowwalk because it briefly supported on onlyonefoot, inappropriate for a tortoise. The rejectedv1 script/candidate/reports are preserved with `_v1` names.

Validation:

```sh
python3 processing/audit_quadruped.py pet_spirit_turtle.glb qa_numeric.json
python3 processing/turtle_gait_qa.py pet_spirit_turtle.glb
```

121frame fullmesh audit +241frame per-footsole/shell audit,front/back24frame playback and sideground playback reviewed. Allclips cycle endpointsRMS0. Slowwalk/run maintain3–4supportingfeet with0aerialframes at8mmcontactthreshold; footminY~2.85mm. Shell1,251points/228distancepairs over241poses:run ratios0.999581..1.000416 (<0.042%change),walk1±5e-8. These are offline flat-ground asset checks, not runtime terrainIK or gameplay integration.
