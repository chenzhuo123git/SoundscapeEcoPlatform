import numpy as np,json
from pathlib import Path
base=Path(__file__).resolve().parents[1]
root=base/'validation/desktop'
audio=np.fromfile(root/'signal.f32',dtype='<f4')
actual=np.fromfile(root/'features.f32',dtype='<f4').reshape(626,256)
mel=np.fromfile(base/'app/src/main/assets/webird_mel_filter_f32.bin',dtype='<f4').reshape(1025,256)
# Independent NumPy FFT and matrix multiplication, following the Swift extractor contract.
phase=np.float32(2)*np.float32(np.pi)*np.arange(2048,dtype=np.float32)/np.float32(2048)
window=np.float32(.5)-np.float32(.5)*np.cos(phase)
padded=np.pad(audio,(1024,1024),mode='reflect')
frames=np.lib.stride_tricks.sliding_window_view(padded,2048)[::256][:626]*window
fft=np.fft.rfft(frames,axis=1)
power=(fft.real**2+fft.imag**2).astype(np.float32)
energy=power@mel
reference=(10*np.log10(np.maximum(energy,1e-10))+np.float32(13.369))/np.float32(13.162)
diff=np.abs(actual-reference)
result={'reference':'Independent NumPy implementation of Swift feature contract; not an executed Core ML comparison','shape':list(actual.shape),'max_abs':float(diff.max()),'mean_abs':float(diff.mean()),'p99_abs':float(np.percentile(diff,99)),'acceptance_max_abs':0.005,'passed':bool(diff.max()<.005)}
(root/'feature-comparison.json').write_text(json.dumps(result,indent=2))
print(json.dumps(result,indent=2))
assert result['passed']

