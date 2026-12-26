/* spark_flattening: flattening coefficients for n cells.
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * f_k is computed once per k = -1..n with a rolling window of three
 * values (F0 = f_{k-2}, F1 = f_{k-1}, F2 = f_k). For k >= 1 the
 * coefficient flat[k-1] = min(F0, F1, F2) is stored. No stack or heap
 * use; no calls.
 */

    .section .rodata
    .align 8
.LC_one:  .double 1.0
.LC_085:  .double 0.85
.LC_075:  .double 0.75
.LC_half: .double 0.5
.LC_eta:  .double 1e-99
.LC_zero: .double 0.0

    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Constants */
    movsd   .LC_one(%rip), %xmm13        /* 1.0 */
    movsd   .LC_085(%rip), %xmm8         /* 0.85 */
    movapd  %xmm8, %xmm14
    subsd   .LC_075(%rip), %xmm14        /* xmm14 = 0.85 - 0.75 */
    movsd   .LC_075(%rip), %xmm15        /* 0.75 */
    movsd   .LC_half(%rip), %xmm7        /* 0.5 (= 0.75 - 0.25) */
    movsd   .LC_eta(%rip), %xmm9         /* 1e-99 */
    movsd   .LC_zero(%rip), %xmm6        /* 0.0 */

    /* Loop state: k = -1, cell pointer for cell k+3, output pointer for flat[k-1] */
    movq    $-1, %r8
    leaq    112(%rsi), %r10              /* &q[7*2] */
    leaq    -16(%rdx), %r11              /* &flat[-2] */
    movapd  %xmm13, %xmm10               /* F0 = 1.0 */
    movapd  %xmm13, %xmm11               /* F1 = 1.0 */

.Lloop:
    /* dp = |p_{j+1} - p_{j-1}| */
    movsd   88(%r10), %xmm0              /* p_{j+1} */
    movsd   -24(%r10), %xmm1             /* p_{j-1} */
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                 /* p+ - p- */
    subsd   %xmm0, %xmm1                 /* p- - p+ */
    maxsd   %xmm1, %xmm2                 /* xmm2 = dp */
    movapd  %xmm2, %xmm0                 /* xmm0 = dp */

    /* den = max(eta, |p_{j+2} - p_{j-2}|) */
    movsd   144(%r10), %xmm3             /* p_{j+2} */
    movsd   -80(%r10), %xmm4             /* p_{j-2} */
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5                 /* p+2 - p-2 */
    subsd   %xmm3, %xmm4                 /* p-2 - p+2 */
    maxsd   %xmm4, %xmm5                 /* |p+2 - p-2| */
    movapd  %xmm9, %xmm4                 /* eta */
    maxsd   %xmm5, %xmm4                 /* den */

    /* b = dp / den */
    movapd  %xmm0, %xmm1
    divsd   %xmm4, %xmm1                 /* xmm1 = b */

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    movapd  %xmm8, %xmm2
    subsd   %xmm1, %xmm2                 /* 0.85 - b */
    divsd   %xmm14, %xmm2
    minsd   %xmm13, %xmm2
    maxsd   %xmm6, %xmm2                 /* xmm2 = a */

    /* Z = dp / (gamma_j * p_j) */
    movsd   32(%r10), %xmm3              /* p_j */
    mulsd   40(%r10), %xmm3              /* gamma_j * p_j */
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4                 /* xmm4 = Z */

    /* z = min(1, (0.75 - Z) / (0.75 - 0.25)) */
    movapd  %xmm15, %xmm3
    subsd   %xmm4, %xmm3                 /* 0.75 - Z */
    divsd   %xmm7, %xmm3
    minsd   %xmm13, %xmm3

    /* g = max(a, z) */
    maxsd   %xmm2, %xmm3                 /* xmm3 = g */

    /* f = g if u_{j+1} < u_{j-1}, else 1 */
    movsd   64(%r10), %xmm4              /* u_{j+1} */
    movsd   -48(%r10), %xmm5             /* u_{j-1} */
    ucomisd %xmm4, %xmm5                 /* flags for u_{j-1} vs u_{j+1} */
    ja      .Lcond_ok                    /* taken iff u_{j-1} > u_{j+1} (NaN: not taken) */
    movapd  %xmm13, %xmm3                /* f = 1 */
.Lcond_ok:
    movapd  %xmm3, %xmm12                /* F2 = f_k */

    /* if k >= 1: flat[k-1] = min(F0, F1, F2) */
    cmpq    $1, %r8
    jl      .Lskip
    movapd  %xmm10, %xmm1
    minsd   %xmm11, %xmm1
    minsd   %xmm12, %xmm1
    movsd   %xmm1, (%r11)
.Lskip:
    /* Shift window */
    movapd  %xmm11, %xmm10               /* F0 = F1 */
    movapd  %xmm12, %xmm11               /* F1 = F2 */

    addq    $56, %r10                    /* next cell (7 doubles) */
    addq    $8, %r11                     /* next output element */
    incq    %r8
    cmpq    %rdi, %r8
    jle     .Lloop

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
