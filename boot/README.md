# 随包固件

来自 <https://github.com/raspberrypi/firmware>（`stable` 分支 `boot/`），
按 `LICENCE.broadcom` 分发。

```text
bootcode.bin            第一阶段引导
start.elf               固件主程序（BCM2837 / Pi 3B）
fixup.dat               内存布局修正
LICENCE.broadcom        授权文本
overlays/disable-bt.dtbo  把 PL011 从蓝牙手里拿回 GPIO14/15
```

`tools/prepare_sdcard.sh` 会优先用这里的文件，**不需要联网**。
`kernel8.img` 与 `config.txt` 由构建过程生成，不放在这里。
