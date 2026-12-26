# ---------------------------------------------------------------------------
# spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V AMD64 ABI:
#   rdi = n       (>= 1)
#   rsi = q       (7 doubles per cell, cells -1 .. n)
#   xmm0 = tiny   (> 0)   (third argument in xmm0)
#   rdx = shock   (n longs, output)
# ---------------------------------------------------------------------------
# Per cell layout (cell base = q + 56*(i+1)):
#   +0  density rho        +8  x-velocity u    +16 y-velocity
#   +24 z-velocity         +32 pressure p      +40 gamma   +48 internal energy
# ---------------------------------------------------------------------------
# r8 walks &p[i-1] = q + 56*i + 32
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    leaq    32(%rsi), %r8             # &p[i-1] for i = 0
    movq    %rdi, %rcx                # loop counter = n

    # loop-invariant constants
    movsd   .Lc_half(%rip), %xmm12    # 0.5
    movsd   .Lc_tenth(%rip), %xmm13   # 0.1
    movapd  .Lc_abs(%rip), %xmm14     # |abs| mask (clear sign bit of lane 0)
    xorpd   %xmm15, %xmm15            # 0.0 (for negation)

.Lloop:
    # ---- pressures of cells i-1, i, i+1 --------------------------------
    movsd    (%r8),      %xmm1        # p[i-1]
    movsd    56(%r8),    %xmm2        # p[i]
    movsd    112(%r8),   %xmm3        # p[i+1]

    # pmin = min(p[i-1], p[i], p[i+1]);  t = 0.5 * pmin
    movapd   %xmm1, %xmm4
    minsd    %xmm2, %xmm4
    minsd    %xmm3, %xmm4             # pmin
    mulsd    %xmm12, %xmm4            # t = 0.5 * pmin

    # grad = |0.5 * (p[i+1] - p[i-1])|
    movapd   %xmm3, %xmm5
    subsd    %xmm1, %xmm5
    mulsd    %xmm12, %xmm5
    andpd    %xmm14, %xmm5            # grad

    # div = 0.5 * (u[i+1] - u[i-1]);  u[j] is 24 bytes below p[j]
    movsd    88(%r8),  %xmm6          # u[i+1]
    subsd   -24(%r8),  %xmm6          # u[i+1] - u[i-1]
    mulsd    %xmm12,   %xmm6          # div

    # ---- c[i-1] = sqrt(gamma * p / max(rho, tiny)) ----------------------
    movsd     8(%r8),  %xmm7          # gamma[i-1]
    mulsd     %xmm1,   %xmm7          # gamma * p
    movsd   -32(%r8),  %xmm8          # rho[i-1]
    maxsd     %xmm0,   %xmm8          # max(rho, tiny)
    divsd     %xmm8,   %xmm7
    sqrtsd    %xmm7,   %xmm7          # c[i-1]

    # ---- c[i] -----------------------------------------------------------
    movsd    64(%r8),  %xmm8          # gamma[i]
    mulsd     %xmm2,   %xmm8
    movsd    24(%r8),  %xmm9          # rho[i]
    maxsd     %xmm0,   %xmm9
    divsd     %xmm9,   %xmm8
    sqrtsd    %xmm8,   %xmm8          # c[i]

    # ---- c[i+1] ----------------------------------------------------------
    movsd   120(%r8),  %xmm10         # gamma[i+1]
    mulsd     %xmm3,   %xmm10
    movsd    80(%r8),  %xmm9          # rho[i+1]
    maxsd     %xmm0,   %xmm9
    divsd     %xmm9,   %xmm10
    sqrtsd    %xmm10,  %xmm10         # c[i+1]

    # ---- cmin = min(c[i-1], c[i], c[i+1]) -> 0.1 * cmin -> negation ------
    movapd    %xmm7,   %xmm11
    minsd     %xmm8,   %xmm11
    minsd     %xmm10,  %xmm11         # cmin
    mulsd     %xmm13,  %xmm11         # b = 0.1 * cmin
    movapd    %xmm15,  %xmm9          # 0.0
    subsd     %xmm11,  %xmm9          # neg = -(0.1 * cmin)   (exact negation)

    # ---- test 1: grad >= 0.5 * pmin  (C '>=': false on unordered) --------
    # comisd xmm5(grad), xmm4(t): CF=1 iff grad < t OR unordered
    comisd    %xmm4,   %xmm5
    setnc     %al                     # pass1 = (grad >= 0.5*pmin)

    # ---- test 2: -(0.1*cmin) >= div --------------------------------------
    # comisd xmm9(neg), xmm6(div): CF=1 iff neg < div OR unordered
    comisd    %xmm6,   %xmm9
    setnc     %r10b                   # pass2 = (-(0.1*cmin) >= div)

    andb      %r10b,   %al            # shock = pass1 & pass2
    movzbq    %al,     %r11
    movq      %r11,    (%rdx)

    # ---- advance ---------------------------------------------------------
    addq      $8,      %rdx
    addq      $56,     %r8
    decq      %rcx
    jne       .Lloop

    retq
.Lend_shockdetect:
    .size spark_shockdetect, .Lend_shockdetect - spark_shockdetect

# ---------------------------------------------------------------------------
    .section .rodata
    .p2align 4
.Lc_abs:                          # andpd mask: clear sign bit of low double
    .quad  0x7fffffffffffffff
    .quad  0x0000000000000000
.Lc_half:                         # 0.5
    .quad  0x3fe0000000000000
.Lc_tenth:                        # 0.1 (nearest double)
    .quad  0x3fb999999999999a
