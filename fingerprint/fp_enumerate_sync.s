// Replacement for G0345D stock fingerprint_enumerate @ 0x836c (legacy HAL 2.1
// async signature) implementing the HAL 1.0/2.0 synchronous enumerate contract
// expected by hardware/lineage/interfaces/biometrics/fingerprint/2.0.
// Assembled words are embedded in patch_fp_enumerate.py; keep in sync.
.text
.global fp_enumerate_sync
fp_enumerate_sync:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x1             // results
    mov x20, x2             // max_size ptr
    ldr w21, [x2]
    cbz w21, zero_out
    mov w3, #5              // stock async buffer holds 40 bytes = 5 pairs
    cmp w21, w3
    csel w21, w21, w3, ls
    lsl w21, w21, #3
    str w21, [sp, #40]
    mov x0, x19
    add x1, sp, #40
    bl 0xcc50               // goodix_sensor_fp_enumerate(results, &bytes)
    cbnz w0, fail
    ldr w21, [sp, #40]
    cbz w21, empty
    lsr w21, w21, #3
    str w21, [x20]
    mov w0, #0
    b out
zero_out:
    str wzr, [x20]
    mov w0, #0
    b out
empty:
    str wzr, [x19]          // one fid=0 placeholder: HIDL must see remaining=0
    str wzr, [x19, #4]
    mov w21, #1
    str w21, [x20]
    mov w0, #0
    b out
fail:
    str wzr, [x20]
out:
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret