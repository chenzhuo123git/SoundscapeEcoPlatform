# BV1etVozqEQw · P1 鸟声音频

来源：[B 站视频 P1](https://www.bilibili.com/video/BV1etVozqEQw/?p=1)，标题为“100种最好听的鸟叫声大全，百鸟争鸣，最美声音在自然343”。这里只下载和处理了 P1；P2 未下载。

- `source.mp4`：P1 原视频（约 16 分 26 秒）。
- `source.info.json`、`source.jpg`：下载时保存的元数据和封面。
- `audio_segments/`：按画面编号 1–100 对应镜头切出的 100 个单声道、48 kHz FLAC 文件。
- `labels.csv`：视频画面鸟名、原镜头边界、实际音频边界及文件路径。`quality_note=shorter_than_3_seconds` 表示片段不足 3 秒。
- `boundaries.json`、`segment_by_overlay.py`：手工复核的镜头边界及可重跑的切分脚本。

标签是视频画面原文的转录；“100”指 100 个不同的画面标签，并不代表物种鉴定或鸟声来源已经独立核实。音频只做了逐镜头裁切、单声道混合与 FLAC 转码，**没有**去除背景音乐、人声、其他鸟声或噪声，也没有逐次鸣叫的精细分割。做模型测试前应按用途审核内容，尤其注意很短的第 1、19、28、32、56、57 号。
