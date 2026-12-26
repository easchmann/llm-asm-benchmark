# spark_flattening - flattening coefficient computation
#
# void spark_flattening(long n, const double *q, double *flat)
#
# System V AMD64: rdi = n, rsi = q, rdx = flat
#
# Cell layout (7 doubles per cell, cell c at byte offset 56*(c+3) from q):
#   rho[c]    : +0    (byte 56c + 168)
#   ux[c]     : +8    (byte 56c + 176)
#   uy[c]     : +16   (byte 56c + 184)
#   uz[c]     : +24   (byte 56c + 192)
#   p[c]      : +32   (byte 56c + 200)
#   gamma[c]  : +40   (byte 56c + 208)
#   e[c]      : +48   (byte 56c + 216)

    .section .rodata
    .p2align 4
.LCabs:                       # absolute-value mask (two doubles)
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LCeps:
    .double 1e-99
.LCone:
    .double 1.0
.LCc085:
    .double 0.85
.LCc010:
    .double 0.1
.LCc075:
    .double 0.75
.LCc050:
    .double 0.5

    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    # ---- load constants into registers (kept across the whole call) ----
    movapd  xmm8,  .LCabs(%rip)      # |x| mask
    movsd   xmm9,  .LCeps(%rip)      # 1e-99
    movsd   xmm10, .LCone(%rip)      # 1.0
    xorpd   xmm11, xmm11             # 0.0
    movsd   xmm12, .LCc085(%rip)     # 0.85
    movsd   xmm13, .LCc010(%rip)     # 0.1
    movsd   xmm14, .LCc075(%rip)     # 0.75
    movsd   xmm15, .LCc050(%rip)     # 0.5

    xor     r8d, r8d                 # r8 = i  (0 .. n-1)

.Louter:
    movapd  xmm7, xmm10               # running minimum, init 1.0 (all j-values <= 1)
    lea     rcx, [r8 - 1]             # rcx = j = i-1
    mov     r9d, 2                    # inner iteration counter (3 j's)

.Ljloop:
    # r10 = q + 56*j   (base for all field accesses of cell j)
    mov     rax, rcx
    imul    rax, rax, 56
    lea     r10, [rsi + rax]

    # ---- d = |p[j+1] - p[j-1]| ----
    movsd   xmm0, [r10+256]           # p[j+1]
    subsd   xmm0, [r10+144]           # p[j+1] - p[j-1]
    andpd   xmm0, xmm8                # d

    # ---- denom = max(|p[j+2] - p[j-2]|, 1e-99) ----
    movsd   xmm1, [r10+312]           # p[j+2]
    subsd   xmm1, [r10+88]            # p[j+2] - p[j-2]
    andpd   xmm1, xmm8                # |p[j+2] - p[j-2]|
    maxsd   xmm1, xmm9                # but by no less than 1e-99

    # ---- beta = d / denom ----
    movapd  xmm2, xmm0
    divsd   xmm2, xmm1                # beta

    # ---- a = clamp01((0.85 - beta) / (0.85 - 0.75)) ----
    movapd  xmm3, xmm12               # 0.85
    subsd   xmm3, xmm2                # 0.85 - beta
    divsd   xmm3, xmm13               # / 0.1
    minsd   xmm3, xmm10               # clamp: min 1
    maxsd   xmm3, xmm11               # clamp: max 0

    # ---- z = d / (gamma_j * p_j) ----
    movsd   xmm4, [r10+200]           # p[j]
    mulsd   xmm4, [r10+208]           # gamma[j] * p[j]
    divsd   xmm0, xmm4                # z (reuses xmm0, d no longer needed)

    # ---- b = min((0.75 - z) / (0.75 - 0.25), 1) ----
    movapd  xmm5, xmm14               # 0.75
    subsd   xmm5, xmm0                # 0.75 - z
    divsd   xmm5, xmm15               # / 0.5
    minsd   xmm5, xmm10               # capped at 1

    # ---- if ux[j+1] < ux[j-1] : v = max(a, b)   else  v = 1 ----
    movsd   xmm6, [r10+240]           # ux[j+1]
    ucomisd xmm6, [r10+128]           # compare with ux[j-1]
    jae     .Lvone                    # not smaller -> v = 1
    maxsd   xmm3, xmm5                # v = max(a, b)
    jmp     .Lacc
.Lvone:
    movapd  xmm3, xmm10               # v = 1
.Lacc:
    minsd   xmm7, xmm3                # accumulate minimum over the three j's

    inc     rcx                       # next j
    dec     r9d
    jns     .Ljloop

    # ---- flat[i] = min over j = i-1, i, i+1 ----
    movsd   [rdx + r8*8], xmm7

    inc     r8
    cmp     r8, rdi
    jb      .Louter

    ret
    .size spark_flattening, .-spark_flattening
