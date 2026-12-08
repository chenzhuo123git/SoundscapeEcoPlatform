import torch, re, struct, hashlib, json
from pathlib import Path
torch.set_num_threads(2)
base=Path(r'E:\鸟声App安卓开发交接_20260907')
mil=(base/'iOS工程/SoundscapeEcoPlatform/ModelResources/JiangsuWeBirdConvNeXt.mlmodelc/model.mil').read_text()
weight=base/'iOS工程/SoundscapeEcoPlatform/ModelResources/JiangsuWeBirdConvNeXt.mlmodelc/weights/weight.bin'
ckpt=torch.load(base/'Android工程/model_source/model_best.pt',map_location='cpu',weights_only=True)
print('checkpoint tensors',len(ckpt))
with weight.open('rb') as f:
    f.seek(64);print('blob header',f.read(64).hex())
for line in mil.splitlines():
    if 'BLOBFILE' in line:
        print(line[:450]);break
print('first keys',[(k,list(v.shape)) for k,v in list(ckpt.items())[:6]])

