# Reproduce65-bone Wood Golem

Python3.11, NumPy/SciPy/Pillow. Raw Tripo export retained with66bones; extra neutral_bone weighted only vertex49148 and had no channels, creating huge spikes. InputSHA-256 `104d2a427a761fe5071535be9343601e202857f805e15d47c91a7bb6b8e63285`.

```sh
python3 processing/remove_neutral_bone.py enemy_wood_golem_rigged_raw.glb enemy_wood_golem_rigged65.glb
python3 processing/prepare_biped.py enemy_wood_golem_rigged65.glb enemy_wood_golem.glb idle,walk,run,slash 0.03539
```

First step assigns the single erroneousvertex normalizedone-ringneighbourweights, removes neutraljoint/node and remaps references;65standardMixamobones stay. Secondstep closes idle/walk/run loops, anchorshipsXZ and raisesY0.03539m at originalscale. Slash remains originalnonloop action. Geometry/indices/materials/textures unchanged. Bothsteps rerun and reproduced finalSHA-256 `68735276b4fe6801af51f4bda8a218e9c4b04e9bb6581d4499fdb07be3c4cdde` byte-for-byte.
