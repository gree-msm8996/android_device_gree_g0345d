# G0345D treble_blobs：gx_fpd 加工记录

当前文件：`gx_fpd`，203585 B，md5 `a45230ab278e17eb45c1b41939d2d72d`。

## 来源

G0345D 原厂 QFIL `system.img` 中的 Goodix G-ABI daemon（原样备份在
`../fingerprint/stock/gx_fpd`，md5 `bea76fce24f13e0abd8fb16a1293731b`）。
不是 G0215D 的 fa79 daemon；G0345D 的 SPI 数据交换由 `goodixfp` TA 完成，
`gx_fpd` 只是加载 `libfpservice.so` / `libfp_client.so` 并注册 binder 服务
`goodix.fp`。

## 修改

使用 `patchelf` 适配 Lineage 22.2 vendored 库环境：

- 移除不再提供的 legacy NEEDED（如 `libandroid_runtime.so` 等）；
- `libstdc++.so` → `libstdc++_vendor.so`；
- 增加 `libshim_binder.so`（导出 vendor 侧缺失的 binder 兼容符号）。

验证：

```bash
readelf -d device/gree/g0345d/treble_blobs/gx_fpd | grep NEEDED
# 应包含 libshim_binder.so、libstdc++_vendor.so、libbinder.so 等
adb shell getprop init.svc.vendor.gx_fpd   # running
```

## 运行时配套

`device.mk` 将本文件安装为 `/vendor/bin/gx_fpd`，并在
`init/init.target.rc` 中声明 `service vendor.gx_fpd`（`user system`，
`group system drmrpc`）。`file_contexts` 把该可执行文件标为
`hal_fingerprint_default_exec`，与 `/vendor/bin/hw/fingerprint.qcom.so`
同域。指纹栈其余库、TA 固件、SELinux 规则和补丁脚本见
`../fingerprint/BLOBS.md`。