# ---------------------------------------------------------------------------
# spark_flattening(long n, const double *q, double *flat)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only SSE2 scalar double instructions (no calls, no AVX-512).
#
# Layout: cell c (from -3 to n+2) occupies 7 consecutive doubles
# (rho, ux, uy, uz, p, gamma, e) at q + 56*(c+3); 56 bytes per cell.
#
# For every output cell i (0..n-1) the three neighbour summaries for
# j = i-1, i, i+1 are evaluated and flat[i] is their minimum.
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    endbr64                         # required for indirect calls under CET/IBT

    # ---------------- load constants ----------------
    # xmm8 = |abs mask|, xmm9 = 1e-99, xmm10 = 1.0, xmm11 = 0.0,
    # xmm12 = 0.85, xmm13 = 10.0, xmm14 = 0.75, xmm15 = 2.0
    movsd   .Labs(%rip),  %xmm8
    movsd   .Ltiny(%rip), %xmm9
    movsd   .Lone(%rip),  %xmm10
    movsd   .Lzero(%rip), %xmm11
    movsd   .Lp85(%rip),  %xmm12
    movsd   .Lten(%rip),  %xmm13
    movsd   .Lp75(%rip),  %xmm14
    movsd   .Ltwo(%rip),  %xmm15

    # ---------------- compute loop bounds ----------------
    # end base  = q + 56*(n+2)   (exclusive)
    # rsi       = q + 56*2       (base for j = i-1 when i = 0)
    mov     %rsi, %rax
    imul    $56, %rax, %rax
    lea     112(%rsi,%rax), %r9
    lea     112(%rsi), %rsi

    # ---------------- outer loop over cells i ----------------
.Louter:
    mov     %rsi, %rcx              # rcx -> base of cell j (starts at j = i-1)
    movsd   %xmm10, %xmm6           # running minimum (=1.0, values never exceed 1)
    mov     $3, %r10d               # three values of j

    # ---------------- inner loop over j ----------------
.Linner:
    # d = |p(j+1) - p(j-1)|
    movsd   88(%rcx), %xmm0         # p(j+1)
    subsd   -24(%rcx), %xmm0        # - p(j-1)
    andpd   %xmm8, %xmm0            # |d|
    movsd   %xmm0, %xmm4            # keep d for z

    # dp = |p(j+2) - p(j-2)|, denominator = max(dp, 1e-99)
    movsd   144(%rcx), %xmm1        # p(j+2)
    subsd   -80(%rcx), %xmm1        # - p(j-2)
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1            # max(dp, 1e-99)

    # beta = d / den
    divsd   %xmm1, %xmm0

    # a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    movsd   %xmm12, %xmm2           # 0.85
    subsd   %xmm0, %xmm2            # 0.85 - beta
    mulsd   %xmm13, %xmm2           # / 0.1  ( * 10 )
    maxsd   %xmm11, %xmm2           # lower clamp at 0
    minsd   %xmm10, %xmm2           # upper clamp at 1

    # z = d / (gamma_j * p_j)
    movsd   40(%rcx), %xmm3         # gamma of cell j
    mulsd   32(%rcx), %xmm3         # * p_j
    divsd   %xmm3, %xmm4            # z

    # b = min((0.75 - z) / (0.75 - 0.25), 1)
    movsd   %xmm14, %xmm0           # 0.75
    subsd   %xmm4, %xmm0            # 0.75 - z
    mulsd   %xmm15, %xmm0           # / 0.5  ( * 2 )
    minsd   %xmm10, %xmm0           # capped at 1

    # compressed check: u(j+1) < u(j-1) ?
    movsd   64(%rcx), %xmm5         # u(j+1)
    ucomisd -48(%rcx), %xmm5        # compare with u(j-1)
    jb      .Lcompressed            # u(j+1) < u(j-1) -> compression
    movsd   %xmm10, %xmm2           # otherwise value for j is 1
.Lcompressed:
    maxsd   %xmm0, %xmm2            # max(a, b)
    minsd   %xmm2, %xmm6            # running minimum

    add     $56, %rcx               # next j
    dec     %r10d
    jne     .Linner

    # ---------------- store flat[i] ----------------
    movsd   %xmm6, (%rdx)
    add     $8, %rdx
    add     $56, %rsi
    cmp     %r9, %rsi
    jne     .Louter

    ret
.Lend_spark_flattening:
    .size   spark_flattening, .Lend_spark_flattening - spark_flattening

# ---------------------------------------------------------------------------
    .section .rodata
    .align 8
.Labs:      .quad 0x7fffffffffffffff    # clears sign bit of a double
.Ltiny:     .double 1e-99
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lp85:      .double 0.85
.Lten:      .double 10.0
.Lp75:      .double 0.75
.Ltwo:      .double 2.0

    .section .note.GNU-stack,"",@progbits
