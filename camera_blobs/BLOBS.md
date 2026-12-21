# G0345D camera_blobs —— 改过字节的相机 blob 与重做方法

本目录保存 **G0345D stock（QFIL 回读包）** 里三个平台相机 blob 的补丁版；vendor 树
（`vendor/gree/g0345d/proprietary/`）保留对应 stock 原字节作为补丁输入。本目录三个
文件由 `device.mk` 覆盖安装到 `/vendor/bin`、`/vendor/lib`。

权威来源：`refdir/G0345D_QFIL.7z` -> `system.img`（Android 7.1.2，N2G47H），已解包到
`work/stock_g0345d_system/`。

三个文件与 G0215D / G0245D 的 stock 字节都不同（G0345D 是 Android 7 相机栈），不能
直接复用其他机型的补丁版。

---

## mm-qcamera-daemon

- 最终文件：`mm-qcamera-daemon`，37641 B，sha1
  `322c04616c9a7a842c3257e41a5f7d945d256ff7`
- stock 输入：`system/bin/mm-qcamera-daemon`，30372 B，sha1
  `302ac37d19017952922052c5a7b5cfa639259f46`
- 补丁 1（socket 目录等长改写）：`/data/misc/camera/` -> `/data/vendor/qcam/`
  （均 18 字节，全文件仅一处；改写后 `/data/vendor/qcam/` 位于偏移 `0x56f7`）。
  让 daemon 与源码 HAL 共用 `/data/vendor/qcam`。
- 补丁 2（DT_NEEDED）：`patchelf --add-needed libshim_mutex.so`（插到 DT_NEEDED 最前）。
  stock daemon 的 `CAM_stopisp` 线程存在二次销毁 pthread_mutex，Android 11 bionic 会
  abort；`device/gree/msm8996-common/camera_shims/libshim_mutex.c` 提供兼容实现。不能
  依赖 LD_PRELOAD：init 切换 uid/domain 后 `AT_SECURE=1`，bionic 忽略 LD_PRELOAD。
- 验证：
  ```bash
  readelf -d camera_blobs/mm-qcamera-daemon | grep NEEDED | head -1
  # NEEDED 第一条应为 libshim_mutex.so
  strings -a camera_blobs/mm-qcamera-daemon | grep qcam
  # 应包含 /data/vendor/qcam/cam_socket%d
  ```

重做：
```bash
cp work/stock_g0345d_system/bin/mm-qcamera-daemon \
   workdir/android_device_gree_g0345d/camera_blobs/
python3 - <<'PY'
p='workdir/android_device_gree_g0345d/camera_blobs/mm-qcamera-daemon'
d=bytearray(open(p,'rb').read()); a=b'/data/misc/camera/'; b=b'/data/vendor/qcam/'
assert len(a)==len(b); i=d.find(a); assert i>=0 and d.find(a,i+1)<0
d[i:i+len(a)]=b; open(p,'wb').write(d)
PY
patchelf --add-needed libshim_mutex.so \
   workdir/android_device_gree_g0345d/camera_blobs/mm-qcamera-daemon
```

---

## libmmcamera2_sensor_modules.so

- 最终文件：`libmmcamera2_sensor_modules.so`，958944 B（与 stock 等长），sha1
  `665b20f86a8be4139b7d3dc3cad355b565cc53a9`
- stock 输入：`system/vendor/lib/libmmcamera2_sensor_modules.so`，958944 B，sha1
  `7e45231614383a788bfc3d4323104fc561f435d4`
- 补丁 1（XML 目录等长改写）：`/system/etc/camera/` -> `/vendor/etc/camera/`
  （均 19 字节，全文件一处；改写后位于偏移 `0x608b7`）。让 Android 7 sensor 模块
  从 Treble 的 `/vendor/etc/camera/` 读取 `camera_config.xml` 与各 chromatix XML。
- 补丁 2（qcam 目录等长改写）：全部 5 处 `/data/misc/camera/` ->
  `/data/vendor/qcam/`，改写后依次位于偏移
  `0x60844`、`0x6fbe2`、`0x6fc56`、`0x6fd4c`、`0x72e24`（均等长）。
- 重做时按上述两个等长替换循环处理，并校验 `sha1sum` 与本文一致。

---

## libmmcamera2_stats_modules.so

- 最终文件：`libmmcamera2_stats_modules.so`，448025 B（patchelf 重排 dynamic 段后
  比 stock 424968 B 大，属正常），sha1
  `0ed5095ec83c10b0eb2f0ca9fd047d89ed27ae22`
- stock 输入：`system/vendor/lib/libmmcamera2_stats_modules.so`，424968 B，sha1
  `2cefe592b2d351f55b2b9cb90fe530380023adc0`
- 补丁 1：`patchelf --remove-needed libgui.so`（full Treble 后 vendor 无法解析
  `/system/lib` 的 libgui.so）。
- 补丁 2：`patchelf --replace-needed libandroid.so libcamshim.so`（模块所需的 A6 NDK
  ALooper/ASensor 桩由 common 源码 `libcamshim` 提供）。
- 验证：
  ```bash
  readelf -d camera_blobs/libmmcamera2_stats_modules.so | grep NEEDED
  # 不应出现 libgui.so / libandroid.so，应出现 libcamshim.so
  ```

重做：
```bash
cp work/stock_g0345d_system/vendor/lib/libmmcamera2_stats_modules.so \
   workdir/android_device_gree_g0345d/camera_blobs/
patchelf --remove-needed libgui.so \
   workdir/android_device_gree_g0345d/camera_blobs/libmmcamera2_stats_modules.so
patchelf --replace-needed libandroid.so libcamshim.so \
   workdir/android_device_gree_g0345d/camera_blobs/libmmcamera2_stats_modules.so
```