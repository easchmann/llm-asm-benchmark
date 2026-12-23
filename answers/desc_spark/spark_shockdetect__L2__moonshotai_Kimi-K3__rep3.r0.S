    .text
    .p2align 4
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

/* void spark_shockdetect(long n,
 *                         const double *q,
 *                         double tiny,
 *                         long *shock)
 *
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 */

spark_shockdetect:
    movapd  %xmm0, %xmm15                 /* tiny */
    movsd   .LC_neg_point_one(%rip), %xmm9
    movsd   .LC_point_five(%rip), %xmm10
    movapd  .LC_abs_mask(%rip), %xmm11

    xorl    %ecx, %ecx                    /* i = 0 */
    movq    %rsi, %r8                     /* address of cell i-1 */

    /* c[-1] */
    movsd   40(%r8), %xmm12               /* gamma */
    mulsd   32(%r8), %xmm12               /* gamma * p */
    movapd  %xmm15, %xmm0
    maxsd   0(%r8), %xmm0                 /* max(rho, tiny) */
    divsd   %xmm0, %xmm12
    sqrtsd  %xmm12, %xmm12

    /* c[0] */
    movsd   96(%r8), %xmm13
    mulsd   88(%r8), %xmm13
    movapd  %xmm15, %xmm0
    maxsd   56(%r8), %xmm0
    divsd   %xmm0, %xmm13
    sqrtsd  %xmm13, %xmm13

    /* c[1] */
    movsd   152(%r8), %xmm14
    mulsd   144(%r8), %xmm14
    movapd  %xmm15, %xmm0
    maxsd   112(%r8), %xmm0
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14

.Lloop:
    /*
     * Current sound speeds:
     *   xmm12 = c[i-1]
     *   xmm13 = c[i]
     *   xmm14 = c[i+1]
     */

    /* p_min = min(p[i-1], p[i], p[i+1]) */
    movsd   32(%r8), %xmm3
    movsd   88(%r8), %xmm4
    minsd   %xmm4, %xmm3
    movsd   144(%r8), %xmm4
    minsd   %xmm4, %xmm3

    /* G = fabs(0.5 * (p[i+1] - p[i-1])) */
    movsd   144(%r8), %xmm5
    subsd   32(%r8), %xmm5
    mulsd   %xmm10, %xmm5
    andpd   %xmm11, %xmm5

    /* Test G >= 0.5 * p_min. */
    movapd  %xmm3, %xmm6
    mulsd   %xmm10, %xmm6
    ucomisd %xmm6, %xmm5                  /* compare G with threshold */
    setae   %al

    /* D = 0.5 * (u[i+1] - u[i-1]) */
    movsd   120(%r8), %xmm6
    subsd   8(%r8), %xmm6
    mulsd   %xmm10, %xmm6

    /* c_min = min(c[i-1], c[i], c[i+1]) */
    movapd  %xmm12, %xmm3
    minsd   %xmm13, %xmm3
    minsd   %xmm14, %xmm3

    /* Test D <= -0.1 * c_min. */
    movapd  %xmm9, %xmm7
    mulsd   %xmm3, %xmm7
    ucomisd %xmm6, %xmm7                  /* compare threshold with D */
    setae   %r9b

    andb    %r9b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx)

    incq    %rcx
    cmpq    %rdi, %rcx
    jae     .Ldone

    /* Calculate c[i+2] for the next iteration. */
    movsd   208(%r8), %xmm0               /* gamma[i+2] */
    mulsd   200(%r8), %xmm0               /* gamma[i+2] * p[i+2] */
    movapd  %xmm15, %xmm1
    maxsd   168(%r8), %xmm1               /* max(rho[i+2], tiny) */
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0

    movapd  %xmm13, %xmm12
    movapd  %xmm14, %xmm13
    movapd  %xmm0, %xmm14

    addq    $56, %r8
    addq    $8, %rdx
    jmp     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0
    .p2align 3
.LC_neg_point_one:
    .double -0.1
.LC_point_five:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
