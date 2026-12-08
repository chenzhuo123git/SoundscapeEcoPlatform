import torch, re, struct, hashlib, json
from pathlib import Path
torch.set_num_threads(2)
base=Path(r'E:\鸟声App安卓开发交接_20260907')
model=base/'iOS工程/SoundscapeEcoPlatform/ModelResources/JiangsuWeBirdConvNeXt.mlmodelc'
ckpt=torch.load(base/'Android工程/model_source/model_best.pt',map_location='cpu',weights_only=True)
hashes={}
for key,tensor in ckpt.items():
    data=tensor.detach().half().numpy().tobytes()
    hashes.setdefault(hashlib.sha256(data).hexdigest(),[]).append(key)
report={'checkpoint_tensors':len(ckpt),'coreml_blobs':0,'exact_fp16_matches':[],'unmatched':[]}
with (model/'weights/weight.bin').open('rb') as f:
    for line in (model/'model.mil').read_text().splitlines():
        if 'BLOBFILE' not in line:continue
        name=re.search(r'> (\w+) = const',line).group(1)
        offset=int(re.search(r'offset = tensor<uint64, \[\]>\((\d+)\)',line).group(1))
        f.seek(offset);magic,dtype,size,start=struct.unpack('<IIQQ',f.read(24))
        f.seek(start);data=f.read(size);digest=hashlib.sha256(data).hexdigest()
        report['coreml_blobs']+=1
        if digest in hashes:report['exact_fp16_matches'].append({'coreml':name,'torch_keys':hashes[digest]})
        else:report['unmatched'].append({'name':name,'size':size,'dtype':dtype,'offset':offset})
out=Path(__file__).resolve().parents[1]/'validation';out.mkdir(exist_ok=True)
(out/'coreml-weight-audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
print({k:len(v) if isinstance(v,list) else v for k,v in report.items()})
print('first unmatched',report['unmatched'][:8])

