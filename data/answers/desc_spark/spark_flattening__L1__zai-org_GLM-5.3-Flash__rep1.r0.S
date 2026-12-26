/* spark_flattening: connection flattening detector (quokka-style) */
/* void spark_flattening(long n, const double *q, double *flat)     */

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff        /* abs mask for doubles */
    .quad 0
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lp85:
    .double 0.85
.Lp75:
    .double 0.75
.Ltenth:
    .double 0.1                     /* 0.85 - 0.75 */
.Lhalf:
    .double 0.5                     /* 0.75 - 0.25 */
.Leps:
    .double 1e-99

    .text
    .globl spark_flattening
    .type  spark_flattening, @function
    .align 16
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    push %rbx
    lea  168(%rsi), %rbx            /* rbx = &q[7*(i+3)], i = 0 */
    movapd .Labs(%rip), %xmm8       /* abs mask */

.Louter:
    movsd .Lone(%rip), %xmm0        /* m = 1 */
    lea  -56(%rbx), %r9             /* r9 = pointer to cell j = i-1 data */
    lea  112(%rbx), %r10            /* inner loop end */
.Linner:
    /* d1 = |p[j+1] - p[j-1]| */
    movsd 88(%r9), %xmm1
    subsd -24(%r9), %xmm1
    andpd %xmm8, %xmm1
    /* d2 = |p[j+2] - p[j-2]| */
    movsd 144(%r9), %xmm2
    subsd -80(%r9), %xmm2
    andpd %xmm8, %xmm2
    /* beta = d1 / max(d2, 1e-99) */
    movsd .Leps(%rip), %xmm3
    maxsd %xmm2, %xmm3
    movaps %xmm1, %xmm2
    divsd %xmm3, %xmm2              /* xmm2 = beta */
    /* f = clamp((0.85 - beta)/0.1, 0, 1) */
    movsd .Lp85(%rip), %xmm4
    subsd %xmm2, %xmm4
    divsd .Ltenth(%rip), %xmm4
    movsd .Lone(%rip), %xmm5
    minsd %xmm4, %xmm5
    maxsd .Lzero(%rip), %xmm5       /* xmm5 = f */
    /* if (u[j+1] < u[j-1]) ... else f = 1 (contributes nothing to min since m <= 1) */
    movsd 64(%r9), %xmm6            /* u[j+1] */
    comisd -48(%r9), %xmm6          /* compare u[j+1] with u[j-1] */
    jae .Lskip                      /* u[j+1] >= u[j-1]: skip */
    /* z = d1 / (gamma[j] * p[j]) */
    movsd 40(%r9), %xmm2            /* gamma[j] */
    mulsd 32(%r9), %xmm2            /* * p[j] */
    divsd %xmm2, %xmm1              /* xmm1 = z */
    /* f = max(f, min(1, (0.75 - z)/0.5)) */
    movsd .Lp75(%rip), %xmm3
    subsd %xmm1, %xmm3
    divsd .Lhalf(%rip), %xmm3
    minsd .Lone(%rip), %xmm3
    maxsd %xmm3, %xmm5
    /* m = min(m, f) */
    minsd %xmm5, %xmm0
.Lskip:
    add $56, %r9
    cmp %r10, %r9
    jne .Linner

    movsd %xmm0, (%rdx)             /* flat[i] = m */
    add $8, %rdx
    add $56, %rbx
    dec %rdi
    jne .Louter

    pop %rbx
    ret
    .size spark_flattening, . - spark_flattening
