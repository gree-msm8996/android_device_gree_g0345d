# g0215d treble_blobs —— 机型专属 gx_fpd 补丁

---

## gx_fpd

最终文件：`gx_fpd`，139137 B（stock 原版 138729 B），sha1 `ee3f3611f013a7fe9c2187e113f1faca6c0efdb7`。

来源：`vendor/gree/g0215d/proprietary/vendor/bin/gx_fpd`（Goodix GF816M 指纹 daemon，
A6 时代 blob 集）。

### 补丁：DT_NEEDED += libshim_binder.so

开机报：

```
CANNOT LINK EXECUTABLE "/vendor/bin/gx_fpd": cannot locate symbol
"_ZN7android22checkCallingPermissionERKNS_8String16E" referenced by
"/vendor/lib64/libfpservice.so"
```

`android::checkCallingPermission(const String16&)` 在 A11 里还在
（`frameworks/native/libs/binder/IServiceManager.cpp:124`），但两个 libbinder 不一样：

| 文件 | 是否导出 |
| --- | --- |
| `/system/lib64/libbinder.so` | 有 |
| `/apex/com.android.vndk.v30/lib64/libbinder.so` | 没有 |

vendor 进程现在只链 vndk 那份。`shims/libshim_binder.cpp` 导出同名符号把这一层判成通过
（谁能连 gx_fpd 的 binder 服务由 SELinux 决定，policy 在
`sepolicy/` 里是完整的）；VNDK 版 libbinder 也不导出 `checkPermission()` /
`IPermissionController`，没法转调真正的实现，所以只能这样降级。

**加载方式**：`patchelf --add-needed libshim_binder.so`（插在 DT_NEEDED 最前面）。
不能用 LD_PRELOAD —— init 做域转换时 `AT_SECURE=1`，bionic 会忽略。

### 验证

```bash
LC_ALL=C readelf -d device/gree/g0215d/treble_blobs/gx_fpd | grep NEEDED | head -2
# 第一条必须是 libshim_binder.so
adb shell getprop init.svc.vendor.gx_fpd      # 应为 running
```




## G0215D 移植说明（2026-12-19）

内容与 g0245d/treble_blobs/gx_fpd 相同（sha1 `ee3f3611...` 的补丁版，由 fa79 闭环
G0215D stock gx_fpd 加 DT_NEEDED=libshim_binder.so）。g0215d/device.mk 安装到
`/vendor/bin/gx_fpd`；vendor/gree/g0215d 保留 stock 字节（fc99a7...）。QFIL 包里
833790b0... 的 gx_fpd 是另一份未适配包，暂不使用，原因见 fingerprint/BLOBS.md。

## G0345D 说明（2026-12-21）

G0345D 沿用 G0215D fa79 闭环的补丁版 `gx_fpd`（139137 B，sha1
`ee3f3611f013a7fe9c2187e113f1faca6c0efdb7`，DT_NEEDED 增加 `libshim_binder.so`），
由 `g0345d/device.mk` 安装到 `/vendor/bin/gx_fpd`；`vendor/gree/g0345d/proprietary`
保留 G0215D stock 字节作为 patch 输入。因 G0345D stock init 未启用指纹服务、且硬件
是否实际启用未实机验证，此套配置属于复用移植，需开机检查
`init.svc.vendor.gx_fpd` 与指纹 HAL 行为。

## 2026-12-21 Lineage 22.2 兼容补丁更新

`gx_fpd` 为适配 `libstdc++.so` 移除，已通过 `patchelf --replace-needed libstdc++.so libstdc++_vendor.so` 处理。当前文件 md5 `82865b886aa6ffc42389c61db18dc4f5`，sha1 `2f8198204934100bb297d91642e8f64f38967a29`；旧记录保留作逆向基线。更多审计结论见 `device/gree/msm8996-common/BLOBS_COMPAT.md`。
