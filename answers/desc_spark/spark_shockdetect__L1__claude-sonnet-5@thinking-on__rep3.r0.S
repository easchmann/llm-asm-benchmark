/* x86-64 AT&T syntax, System V Linux ABI
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q layout: 7 doubles per cell (density, ux, uy, uz, pressure, gamma, e)
 * cell k (k = -1 .. n) is at q + (k+1)*7
 *
 * Arguments on entry:
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .align 8
half_const:
    .quad 0x3FE0000000000000      /* 0.5 */
negpt1_const:
    .quad 0xBFB999999999999A      /* -0.1 */

    .section .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    /* keep tiny around in xmm9 for the whole function */
    movsd   %xmm0, %xmm9
    /* abs mask persistent in xmm14 */
    movapd  abs_mask(%rip), %xmm14

    mov     %rdi, %rcx            /* loop counter = n */

    /* rsi -> cell i-1 ; r8 -> cell i ; r9 -> cell i+1 */
    lea     56(%rsi), %r8
    lea     112(%rsi), %r9

.Lloop:
    /* pressures */
    movsd   32(%rsi), %xmm7       /* p[i-1] */
    movsd   32(%r8),  %xmm8       /* p[i]   */
    movsd   32(%r9),  %xmm10      /* p[i+1] */

    movapd  %xmm7, %xmm4
    minsd   %xmm8, %xmm4
    minsd   %xmm10, %xmm4         /* pmin */

    movapd  %xmm10, %xmm5
    subsd   %xmm7, %xmm5          /* p[i+1]-p[i-1] */
    mulsd   half_const(%rip), %xmm5
    andpd   %xmm14, %xmm5         /* grad = |0.5*(p[i+1]-p[i-1])| */

    movapd  %xmm4, %xmm6
    mulsd   half_const(%rip), %xmm6   /* halfpmin = 0.5*pmin */

    comisd  %xmm6, %xmm5          /* flags = grad - halfpmin */
    setae   %r10b                 /* cond1: grad >= halfpmin */

    /* sound speeds */
    movsd   (%rsi), %xmm1
    maxsd   %xmm9, %xmm1          /* max(rho[i-1],tiny) */
    movsd   40(%rsi), %xmm12
    mulsd   %xmm7, %xmm12
    divsd   %xmm1, %xmm12
    sqrtsd  %xmm12, %xmm11        /* c[i-1] */

    movsd   (%r8), %xmm2
    maxsd   %xmm9, %xmm2
    movsd   40(%r8), %xmm12
    mulsd   %xmm8, %xmm12
    divsd   %xmm2, %xmm12
    sqrtsd  %xmm12, %xmm12        /* c[i] */

    movsd   (%r9), %xmm3
    maxsd   %xmm9, %xmm3
    movsd   40(%r9), %xmm15
    mulsd   %xmm10, %xmm15
    divsd   %xmm3, %xmm15
    sqrtsd  %xmm15, %xmm15        /* c[i+1] */

    movapd  %xmm11, %xmm4
    minsd   %xmm12, %xmm4
    minsd   %xmm15, %xmm4         /* cmin */

    /* velocity divergence */
    movsd   8(%r9), %xmm0
    subsd   8(%rsi), %xmm0
    mulsd   half_const(%rip), %xmm0   /* div = 0.5*(u[i+1]-u[i-1]) */

    movapd  %xmm4, %xmm6
    mulsd   negpt1_const(%rip), %xmm6  /* neg_thresh = cmin*(-0.1) */

    comisd  %xmm0, %xmm6          /* flags = neg_thresh - div */
    setae   %r11b                 /* cond2: neg_thresh >= div */

    and     %r11b, %r10b          /* final = cond1 && cond2 */
    movzbl  %r10b, %eax
    mov     %rax, (%rdx)

    add     $56, %rsi
    add     $56, %r8
    add     $56, %r9
    add     $8,  %rdx
    dec     %rcx
    jnz     .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect
