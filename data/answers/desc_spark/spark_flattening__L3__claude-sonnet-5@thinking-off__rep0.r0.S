/* spark_flattening: compute flattening coefficients
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i (range -3..n+2) at q + 7*(i+3) doubles:
 *   0 density, 1 vx, 2 vy, 3 vz, 4 pressure, 5 gamma, 6 internal energy
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15      /* n */
    movq    %rsi, %r14      /* q base */
    movq    %rdx, %r13      /* flat base */

    movsd   .Lmin_beta_denom(%rip), %xmm15
    movsd   .Lc085(%rip), %xmm14
    movsd   .Lc010(%rip), %xmm13
    movsd   .Lc075(%rip), %xmm12
    movsd   .Lc050(%rip), %xmm11
    movsd   .Lc1(%rip), %xmm10
    pxor    %xmm9, %xmm9

    xorq    %rbx, %rbx     /* i = 0 */

.Lloop_i:
    movq    %rbx, %r12
    decq    %r12           /* j = i-1 */
    call    .Lcompute_val
    movsd   %xmm0, %xmm8

    movq    %rbx, %r12      /* j = i */
    call    .Lcompute_val
    minsd   %xmm0, %xmm8

    movq    %rbx, %r12
    incq    %r12            /* j = i+1 */
    call    .Lcompute_val
    minsd   %xmm0, %xmm8

    movsd   %xmm8, (%r13, %rbx, 8)

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lloop_i

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lcompute_val:
    leaq    3(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %r14, %rax       /* rax = pointer to cell j */

    movsd   -24(%rax), %xmm1   /* P[j-1] */
    movsd   88(%rax), %xmm2    /* P[j+1] */

    movsd   -48(%rax), %xmm3   /* vx[j-1] */
    movsd   64(%rax), %xmm4    /* vx[j+1] */

    comisd  %xmm3, %xmm4
    jae     .Lval_one

    movsd   %xmm2, %xmm0
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0   /* d */

    movsd   -80(%rax), %xmm5    /* P[j-2] */
    movsd   144(%rax), %xmm6    /* P[j+2] */

    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    andpd   .Labs_mask(%rip), %xmm7   /* dd2 */

    maxsd   %xmm15, %xmm7       /* denom */

    movsd   %xmm0, %xmm1
    divsd   %xmm7, %xmm1        /* beta */

    movsd   32(%rax), %xmm5     /* P[j] */
    movsd   40(%rax), %xmm6     /* gamma[j] */
    mulsd   %xmm5, %xmm6
    movsd   %xmm0, %xmm2
    divsd   %xmm6, %xmm2        /* z */

    movsd   %xmm14, %xmm3
    subsd   %xmm1, %xmm3
    divsd   %xmm13, %xmm3
    maxsd   %xmm9, %xmm3
    minsd   %xmm10, %xmm3        /* a */

    movsd   %xmm12, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm10, %xmm4        /* b */

    maxsd   %xmm4, %xmm3
    movsd   %xmm3, %xmm0
    ret

.Lval_one:
    movsd   %xmm10, %xmm0
    ret

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lmin_beta_denom:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
.Lc1:
    .double 1.0
