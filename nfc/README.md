# G0345D NFC（NXP PN548 / libgrnfc 栈）

硬件（`work/g0345d_mtp_full.dts` `i2c@75b6000/nq@28`）：BLSP2 QUP2 i2c_8 `0x28`，
compatible `qcom,nq-nci`，IRQ `tlmm 9`，VEN `tlmm 12`，FIRM `pm8994_gpios 7`，
CLKREQ `pm8994_gpios 10`，eSE 电源 `pm8994_gpios 12`，`qcom,clk-src = "BBCLK2"`。
stock 属性：`ro.nfc.port=I2C`、`persist.nfc.smartcard.config=SIM1,eSE1`。

## 本目录文件（均来自 G0345D stock 原字节）

| 文件 | 安装位置 | stock 来源 |
| --- | --- | --- |
| `libnfc-gree.conf` | `/vendor/etc/libnfc-gree.conf` 及 `/system/etc/libnfc-gree.conf` | `/system/etc/libnfc-gree.conf` |
| `nfcee_access.xml` | `/system/etc/nfcee_access.xml`、`grnfcee_access.xml`、`grnfcse_access.xml` | `/system/etc/nfcee_access.xml` |

`device.mk` 另外从 AOSP `frameworks/native/data/etc/` 安装 NFC feature 权限：
`android.hardware.nfc.xml`、`android.hardware.nfc.hce.xml`、
`android.hardware.nfc.hcef.xml` 到 `/vendor/etc/permissions/`。

## Blobs（由 `vendor/gree/g0345d/g0345d-vendor.mk` 安装）

- `/vendor/bin/esepmdaemon`
- `/vendor/firmware/libpn548ad_fw.so`
- `/vendor/lib64/hw/nfc_nci.gree.default.so`
- `/vendor/lib64/libgrnfc-nci.so`、`libgrnfc_nci_jni.so`、`libesepm.so`、
  `mmi_nfc.so`、`libp61-jcop-kit.so`
- `/vendor/lib/libesepm.so`、`mmi_nfc.so`、`libp61-jcop-kit.so`
- `/system/etc/permissions/com.nxp.nfc.gree.xml`、`com.nxp.mifare.xml`
- `/system/framework/com.nxp.nfc.gree.jar`
- `/system/lib/libnfc_ndef.so`、`/system/lib64/libnfc_ndef.so`
- `/system/lib64/libhardware_legacy.so`

内核侧对应 `CONFIG_NFC_NQ=y`（G0345D defconfig 见 `vendor/gree/g0345d_defconfig`）及
`g0215d: fix camera, FM, PN547 NFC...` 中的 BBCLK2 时钟修复；G0345D DTS 通过
`nq@28` override 增加 `qcom,nq-esepwr = <&pm8994_gpios 12 0>`。

## TODO（重要，与 G0215D 类似）

- common 只提供 `android.hardware.nfc@1.1-service` 包，而 G0345D stock
  `nfc_nci.gree.default.so` / `libgrnfc-nci.so` 是 Gree 定制的 legacy NCI HAL 接口，
  并非标准 NXP HIDL HAL；在接入匹配的 nfc_nci HIDL wrapper 或 NXP pn54x HIDL
  service 前，NFC 功能不能启动。
- 若后续构建被 VCS/VINTF 检查阻断，可临时注释 `device.mk` 中三条 NFC feature
  权限；同时需补 SELinux 对 `/dev/nfc` 或 i2c 设备及 `/vendor/firmware/libpn548ad_fw.so`
  的访问规则。
- `GreeNfcNci.apk` 尚未纳入 vendor 树（当前仅保留 framework jar 与权限 XML）。