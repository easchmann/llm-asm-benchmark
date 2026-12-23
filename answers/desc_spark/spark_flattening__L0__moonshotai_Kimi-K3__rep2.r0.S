    .section .rodata

    .balign 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.Lzero_85:
    .double 0.85
.Lzero_75:
    .double 0.75
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
.Ltiny:
    .double 1.0e-99

    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro STEP pl, pr, pl2, pr2, cg, cp, vl, vr
    /* dp = Q(ii + 1, PRES) - Q(ii - 1, PRES) */
    movsd   \pr(%r8), %xmm0
    subsd   \pl(%r8), %xmm0

    /* dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES) */
    movsd   \pr2(%r8), %xmm1
    subsd   \pl2(%r8), %xmm1

    /* ad = fabs(dp), ad2 = max(fabs(dp2), 1e-99) */
    andpd   %xmm7, %xmm0
    andpd   %xmm7, %xmm1
    maxsd   %xmm8, %xmm1

    /* beta = ad / denominator */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm0

    /* z = ad / (gamma * pressure) */
    movsd   \cg(%r8), %xmm3
    mulsd   \cp(%r8), %xmm3
    divsd   %xmm3, %xmm2

    /* f = (0.85 - beta) / (0.85 - 0.75) */
    movapd  %xmm12, %xmm4
    subsd   %xmm0, %xmm4
    divsd   %xmm10, %xmm4

    /* Clamp f first to at most 1, then to at least 0. */
    minsd   %xmm14, %xmm4
    maxsd   %xmm13, %xmm4

    /* Compressible if Q(ii + 1, VELX) < Q(ii - 1, VELX). */
    movsd   \vl(%r8), %xmm6
    ucomisd \vr(%r8), %xmm6
    ja      .Lcompressible_\@

    movapd  %xmm14, %xmm4
    jmp     .Lupdate_min_\@

.Lcompressible_\@:
    /* fz = (0.75 - z) / (0.75 - 0.25) */
    movapd  %xmm11, %xmm0
    subsd   %xmm2, %xmm0
    divsd   %xmm9, %xmm0

    /* fz = min(fz, 1); there is no lower clamp here. */
    minsd   %xmm14, %xmm0

    /* f = max(f, fz) */
    maxsd   %xmm0, %xmm4

.Lupdate_min_\@:
    /* m = min(m, f) */
    minsd   %xmm4, %xmm15
.endm

    .cfi_startproc
spark_flattening:
    testq   %rdi, %rdi
    jle     .Lreturn

    movapd  .Labs_mask(%rip), %xmm7
    movsd   .Ltiny(%rip), %xmm8
    movsd   .Lhalf(%rip), %xmm9
    movsd   .Lzero_75(%rip), %xmm11
    movsd   .Lzero_85(%rip), %xmm12
    xorpd   %xmm13, %xmm13
    movsd   .Lone(%rip), %xmm14

    /* Evaluate the 0.85 - 0.75 denominator exactly in double precision. */
    movapd  %xmm12, %xmm10
    subsd   %xmm11, %xmm10

    movapd  %xmm14, %xmm15          /* m = 1.0 */
    movq    %rsi, %r8               /* base of q cell storage index i */
    xorl    %ecx, %ecx

.Lcell_loop:
    /* ii = i - 1 */
    STEP    88, 200, 32, 256, 152, 144, 64, 176

    /* ii = i */
    STEP    144, 256, 88, 312, 208, 200, 120, 232

    /* ii = i + 1 */
    STEP    200, 312, 144, 368, 264, 256, 176, 288

    movsd   %xmm15, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    movapd  %xmm14, %xmm15          /* reset m for the next cell */
    cmpq    %rdi, %rcx
    jb      .Lcell_loop

.Lreturn:
    ret
    .cfi_endproc

    .size spark_flattening, .-spark_flattening
    .section .note.GNU-stack,"",@progbits
