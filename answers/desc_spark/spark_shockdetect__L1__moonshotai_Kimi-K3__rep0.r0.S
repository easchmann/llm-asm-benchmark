    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock) */
/*   %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock                          */
/* Cell j (shifted index, j = i+1) occupies q[7j .. 7j+6]:                   */
/*   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e                    */

spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp

    /* scratch buffer of (n+2) doubles for c[], size rounded up to 16 */
    leaq    2(%rdi), %rax
    shlq    $3, %rax
    addq    $15, %rax
    andq    $-16, %rax
    subq    %rax, %rsp
    movq    %rsp, %r10              /* r10 = &c[0] */

    /* constants */
    movsd   .Lhalf(%rip), %xmm9         /* 0.5  */
    movsd   .Lneg_tenth(%rip), %xmm10   /* -0.1 */
    movdqa  .Labs_mask(%rip), %xmm8     /* fabs mask */

    /* pass 1: c[j] = sqrt(gamma[j]*p[j] / max(rho[j], tiny)), j = 0..n+1 */
    leaq    2(%rdi), %rcx
    movq    %rsi, %r8
    movq    %r10, %r9
.Lsound:
    movsd   (%r8), %xmm1            /* rho */
    maxsd   %xmm0, %xmm1            /* max(rho, tiny) */
    movsd   32(%r8), %xmm2          /* p */
    mulsd   40(%r8), %xmm2          /* gamma*p */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%r9)
    addq    $56, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lsound

    /* pass 2: shock detection, i = 0..n-1 */
    /* r8 -> cell i-1 in q (56*i bytes), r9 -> &c[i-1], rdx -> &shock[i] */
    movq    %rdi, %rcx
    movq    %rsi, %r8
    movq    %r10, %r9
.Ldetect:
    /* pmin = min(p[i-1], p[i], p[i+1]) */
    movsd   32(%r8), %xmm1
    minsd   88(%r8), %xmm1
    minsd   144(%r8), %xmm1
    /* grad = |0.5*(p[i+1]-p[i-1])| */
    movsd   144(%r8), %xmm3
    subsd   32(%r8), %xmm3
    mulsd   %xmm9, %xmm3
    pand    %xmm8, %xmm3
    /* cond1 = (grad >= 0.5*pmin) */
    movapd  %xmm9, %xmm4
    mulsd   %xmm1, %xmm4            /* 0.5*pmin */
    cmplesd %xmm3, %xmm4            /* mask: 0.5*pmin <= grad */
    /* cmin = min(c[i-1], c[i], c[i+1]) */
    movsd   (%r9), %xmm5
    minsd   8(%r9), %xmm5
    minsd   16(%r9), %xmm5
    mulsd   %xmm10, %xmm5           /* -0.1*cmin */
    /* div = 0.5*(u[i+1]-u[i-1]) */
    movsd   120(%r8), %xmm6
    subsd   8(%r8), %xmm6
    mulsd   %xmm9, %xmm6
    /* cond2 = (div <= -0.1*cmin) */
    cmplesd %xmm5, %xmm6
    /* shock[i] = cond1 && cond2 */
    pand    %xmm4, %xmm6
    movq    %xmm6, %rax
    andq    $1, %rax
    movq    %rax, (%rdx)
    addq    $56, %r8
    addq    $8, %r9
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldetect

    movq    %rbp, %rsp
    popq    %rbp
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
    .align 16
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
