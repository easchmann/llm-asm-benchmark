# spark_flattening - flattening coefficient computation
#
# void spark_flattening(long n, const double *q, double *flat)
#
# System V AMD64: %rdi = n, %rsi = q, %rdx = flat
#
# Cell layout (7 doubles per cell, cell c at byte offset 56*(c+3) from q):
#   rho[c]    : +0    (byte 56c + 168)
#   ux[c]     : +8    (byte 56c + 176)
#   uy[c]     : +16   (byte 56c + 184)
#   uz[c]     : +24   (byte 56c + 192)
#   p[c]      : +32   (byte 56c + 200)
#   gamma[c]  : +40   (byte 56c + 208)
#   e[c]      : +48   (byte 56c + 216)
#
# With %r10 = q + 56*j (base for cell index j):
#   p[j-2]     = 88(%r10)     p[j-1]   = 144(%r10)    p[j]   = 200(%r10)
#   p[j+1]     = 256(%r10)    p[j+2]   = 312(%r10)
#   ux[j-1]    = 120(%r10)    ux[j+1]  = 232(%r10)
#   gamma[j]   = 208(%r10)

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
    # ---- load constants into registers (kept across the whole loop) ----
    movapd  .LCabs(%rip), %xmm8        # |x| mask
    movsd   .LCeps(%rip), %xmm9        # 1e-99
    movsd   .LCone(%rip), %xmm10       # 1.0
    xorpd   %xmm11, %xmm11             # 0.0
    movsd   .LCc085(%rip), %xmm12      # 0.85
    movsd   .LCc010(%rip), %xmm13      # 0.1
    movsd   .LCc075(%rip), %xmm14      # 0.75
    movsd   .LCc050(%rip), %xmm15      # 0.5

    xor     %r8d, %r8d                 # %r8 = i  (0 .. n-1)

.Louter:
    movapd  %xmm10, %xmm7              # running minimum, init 1.0
    lea     -1(%r8), %rcx              # %rcx = j = i-1
    mov     $2, %r9d                   # inner iteration counter (3 j's)

.Ljloop:
    # %r10 = q + 56*j   (base for all field accesses of cell j)
    imul    $56, %rcx, %rax
    lea     (%rsi,%rax), %r10

    # ---- d = |p[j+1] - p[j-1]| ----
    movsd   256(%r10), %xmm0           # p[j+1]
    subsd   144(%r10), %xmm0           # p[j+1] - p[j-1]
    andpd   %xmm8, %xmm0               # d

    # ---- denom = max(|p[j+2] - p[j-2]|, 1e-99) ----
    movsd   312(%r10), %xmm1           # p[j+2]
    subsd   88(%r10), %xmm1            # p[j+2] - p[j-2]
    andpd   %xmm8, %xmm1               # |p[j+2] - p[j-2]|
    maxsd   %xmm9, %xmm1               # but by no less than 1e-99

    # ---- beta = d / denom ----
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2               # beta

    # ---- a = clamp01((0.85 - beta) / (0.85 - 0.75)) ----
    movapd  %xmm12, %xmm3              # 0.85
    subsd   %xmm2, %xmm3               # 0.85 - beta
    divsd   %xmm13, %xmm3              # / 0.1
    minsd   %xmm10, %xmm3              # clamp: at most 1
    maxsd   %xmm11, %xmm3              # clamp: at least 0

    # ---- z = d / (gamma_j * p_j) ----
    movsd   200(%r10), %xmm4           # p[j]
    mulsd   208(%r10), %xmm4           # gamma[j] * p[j]
    divsd   %xmm4, %xmm0               # z (reuses %xmm0, d no longer needed)

    # ---- b = min((0.75 - z) / (0.75 - 0.25), 1) ----
    movapd  %xmm14, %xmm5              # 0.75
    subsd   %xmm0, %xmm5               # 0.75 - z
    divsd   %xmm15, %xmm5              # / 0.5
    minsd   %xmm10, %xmm5              # capped at 1

    # ---- if ux[j+1] < ux[j-1] : v = max(a, b)   else  v = 1 ----
    movsd   232(%r10), %xmm6           # ux[j+1]
    ucomisd 120(%r10), %xmm6           # compare with ux[j-1]
    jae     .Lvone                     # not smaller -> v = 1
    maxsd   %xmm5, %xmm3               # v = max(a, b)
    jmp     .Lacc
.Lvone:
    movapd  %xmm10, %xmm3              # v = 1
.Lacc:
    minsd   %xmm3, %xmm7               # accumulate minimum over the three j's

    inc     %rcx                       # next j
    dec     %r9d
    jns     .Ljloop

    # ---- flat[i] = min over j = i-1, i, i+1 ----
    movsd   %xmm7, (%rdx,%r8,8)

    inc     %r8
    cmp     %rdi, %r8
    jb      .Louter

    ret
    .size spark_flattening, .-spark_flattening
