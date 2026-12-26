/*
 * spark_weno: WENO-Z reconstruction (scalar SSE2 per cell and variable).
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * SysV args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *            rcx=qm, r8=qp
 */

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq  $144, %rsp

    /* Scratch layout (offsets from rsp):
     *   0 beta1, 8 beta2, 16 beta3, 24 tau,
     *   32 g1, 40 g2, 48 g3,
     *   56 P1, 64 P2, 72 P3, 80 M1, 88 M2, 96 M3,
     *   104 f, 112 (1-f), 120 smalldens, 128 smallpres
     */
    movsd %xmm0, 120(%rsp)
    movsd %xmm1, 128(%rsp)

    testq %rdi, %rdi
    jle   .Ldone

    movq  %rdi, %r14            /* cells remaining        */
    leaq  112(%rsi), %r10       /* q cell i=0 is index 2  */
    movq  %rdx, %r11            /* flat pointer           */
    movq  %rcx, %r12            /* qm cell pointer        */
    movq  %r8,  %r13            /* qp cell pointer        */

.Lcell:
    movsd (%r11), %xmm0         /* f */
    movsd %xmm0, 104(%rsp)
    movsd .LC_ONE(%rip), %xmm1
    subsd %xmm0, %xmm1          /* 1 - f */
    movsd %xmm1, 112(%rsp)

    xorl  %ebx, %ebx            /* variable byte offset 0..48 */

.Lvar:
    /* Load stencil a=q[i-2], b=q[i-1], c=q[i], d=q[i+1], e=q[i+2] */
    movsd -112(%r10,%rbx), %xmm0
    movsd -56(%r10,%rbx), %xmm1
    movsd (%r10,%rbx), %xmm2
    movsd 56(%r10,%rbx), %xmm3
    movsd 112(%r10,%rbx), %xmm4

    /* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
    movapd %xmm1, %xmm5
    addsd  %xmm1, %xmm5          /* 2b */
    movapd %xmm0, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm2, %xmm6          /* a-2b+c */
    movapd %xmm1, %xmm5
    addsd  %xmm1, %xmm5
    addsd  %xmm5, %xmm5          /* 4b */
    movapd %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7          /* 3c */
    movapd %xmm0, %xmm8
    subsd  %xmm5, %xmm8
    addsd  %xmm7, %xmm8          /* a-4b+3c */
    mulsd  %xmm6, %xmm6
    mulsd  .LC13_12(%rip), %xmm6
    mulsd  %xmm8, %xmm8
    mulsd  .LC1_4(%rip), %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm6, 0(%rsp)

    /* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
    movapd %xmm3, %xmm5
    addsd  %xmm3, %xmm5          /* 2d */
    movapd %xmm2, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6          /* c-2d+e */
    movapd %xmm3, %xmm5
    addsd  %xmm3, %xmm5
    addsd  %xmm5, %xmm5          /* 4d */
    movapd %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7          /* 3c */
    subsd  %xmm5, %xmm7
    addsd  %xmm4, %xmm7          /* 3c-4d+e */
    mulsd  %xmm6, %xmm6
    mulsd  .LC13_12(%rip), %xmm6
    mulsd  %xmm7, %xmm7
    mulsd  .LC1_4(%rip), %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 16(%rsp)

    /* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5          /* 2c */
    movapd %xmm1, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm3, %xmm6          /* b-2c+d */
    movapd %xmm1, %xmm7
    subsd  %xmm3, %xmm7          /* b-d */
    mulsd  %xmm6, %xmm6
    mulsd  .LC13_12(%rip), %xmm6
    mulsd  %xmm7, %xmm7
    mulsd  .LC1_4(%rip), %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 8(%rsp)

    /* tau5 = |beta1 - beta3| */
    movsd  0(%rsp), %xmm5
    subsd  16(%rsp), %xmm5
    andpd  .LC_ABS(%rip), %xmm5
    movsd  %xmm5, 24(%rsp)

    /* g_k = 1 + tau5 / (beta_k + eps) */
    movsd  24(%rsp), %xmm5
    movsd  0(%rsp), %xmm6
    addsd  .LC_EPS(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .LC_ONE(%rip), %xmm7
    movsd  %xmm7, 32(%rsp)

    movsd  24(%rsp), %xmm5
    movsd  8(%rsp), %xmm6
    addsd  .LC_EPS(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .LC_ONE(%rip), %xmm7
    movsd  %xmm7, 40(%rsp)

    movsd  24(%rsp), %xmm5
    movsd  16(%rsp), %xmm6
    addsd  .LC_EPS(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .LC_ONE(%rip), %xmm7
    movsd  %xmm7, 48(%rsp)

    /* Candidate polynomials (a..e still in xmm0..xmm4) */
    /* P1 = a/3 - 7b/6 + 11c/6 */
    movsd  %xmm0, %xmm5
    mulsd  .LC1_3(%rip), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  .LC7_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .LC11_6(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 56(%rsp)

    /* P2 = -b/6 + 5c/6 + d/3 */
    movsd  %xmm2, %xmm5
    mulsd  .LC5_6(%rip), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  .LC1_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 64(%rsp)

    /* P3 = c/3 + 5d/6 - e/6 */
    movsd  %xmm2, %xmm5
    mulsd  .LC1_3(%rip), %xmm5
    movsd  %xmm3, %xmm6
    mulsd  .LC5_6(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm4, %xmm6
    mulsd  .LC1_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm5, 72(%rsp)

    /* M1 = -a/6 + 5b/6 + c/3 */
    movsd  %xmm1, %xmm5
    mulsd  .LC5_6(%rip), %xmm5
    movsd  %xmm0, %xmm6
    mulsd  .LC1_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 80(%rsp)

    /* M2 = b/3 + 5c/6 - d/6 */
    movsd  %xmm1, %xmm5
    mulsd  .LC1_3(%rip), %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .LC5_6(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  .LC1_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm5, 88(%rsp)

    /* M3 = 11c/6 - 7d/6 + e/3 */
    movsd  %xmm2, %xmm5
    mulsd  .LC11_6(%rip), %xmm5
    movsd  %xmm3, %xmm6
    mulsd  .LC7_6(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm4, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 96(%rsp)

    /* Plus side: w = (0.1 g1, 0.6 g2, 0.3 g3) */
    movsd  32(%rsp), %xmm5
    mulsd  .LC_0_1(%rip), %xmm5
    movsd  40(%rsp), %xmm6
    mulsd  .LC_0_6(%rip), %xmm6
    movsd  48(%rsp), %xmm7
    mulsd  .LC_0_3(%rip), %xmm7

    movapd %xmm5, %xmm8
    mulsd  56(%rsp), %xmm8       /* w1*P1 */
    movapd %xmm6, %xmm9
    mulsd  64(%rsp), %xmm9       /* w2*P2 */
    addsd  %xmm9, %xmm8
    movapd %xmm7, %xmm9
    mulsd  72(%rsp), %xmm9       /* w3*P3 */
    addsd  %xmm9, %xmm8          /* Sp */

    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5          /* D+ */
    divsd  %xmm5, %xmm8         /* Sp / D+ */
    mulsd  104(%rsp), %xmm8     /* f * ... */
    movsd  112(%rsp), %xmm9
    mulsd  %xmm2, %xmm9         /* (1-f) c */
    addsd  %xmm9, %xmm8         /* u+ */

    /* Minus side: v = (0.3 g1, 0.6 g2, 0.1 g3) */
    movsd  32(%rsp), %xmm5
    mulsd  .LC_0_3(%rip), %xmm5
    movsd  40(%rsp), %xmm6
    mulsd  .LC_0_6(%rip), %xmm6
    movsd  48(%rsp), %xmm7
    mulsd  .LC_0_1(%rip), %xmm7

    movapd %xmm5, %xmm10
    mulsd  80(%rsp), %xmm10      /* v1*M1 */
    movapd %xmm6, %xmm9
    mulsd  88(%rsp), %xmm9       /* v2*M2 */
    addsd  %xmm9, %xmm10
    movapd %xmm7, %xmm9
    mulsd  96(%rsp), %xmm9       /* v3*M3 */
    addsd  %xmm9, %xmm10         /* Sm */

    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5          /* D- */
    divsd  %xmm5, %xmm10
    mulsd  104(%rsp), %xmm10
    movsd  112(%rsp), %xmm9
    mulsd  %xmm2, %xmm9
    addsd  %xmm9, %xmm10         /* u- */

    /* If (u+ - c)(c - u-) <= 0 then u+ = u- = c */
    movapd %xmm8, %xmm5
    subsd  %xmm2, %xmm5          /* u+ - c */
    movapd %xmm2, %xmm6
    subsd  %xmm10, %xmm6         /* c - u- */
    mulsd  %xmm6, %xmm5
    xorpd  %xmm7, %xmm7
    ucomisd %xmm7, %xmm5         /* flags from x vs 0 */
    ja     .Lcond_ok
    movapd %xmm2, %xmm8
    movapd %xmm2, %xmm10
.Lcond_ok:

    /* Clamp: density (v=0) with smalldens, pressure (v=4) with smallpres */
    cmpq   $0, %rbx
    jne    .Lnotd
    maxsd  120(%rsp), %xmm8
    maxsd  120(%rsp), %xmm10
    jmp    .Lstore
.Lnotd:
    cmpq   $32, %rbx
    jne    .Lstore
    maxsd  128(%rsp), %xmm8
    maxsd  128(%rsp), %xmm10

.Lstore:
    movsd  %xmm8,  (%r13,%rbx)   /* qp = u+ */
    movsd  %xmm10, (%r12,%rbx)   /* qm = u- */

    addq   $8, %rbx
    cmpq   $56, %rbx
    jb     .Lvar

    addq   $56, %r10
    addq   $8, %r11
    addq   $56, %r12
    addq   $56, %r13
    decq   %r14
    jnz    .Lcell

.Ldone:
    addq   $144, %rsp
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.LC_ABS:
    .quad 0x7fffffffffffffff
    .quad 0
    .p2align 3
.LC13_12:
    .double 1.0833333333333333
.LC1_4:
    .double 0.25
.LC1_3:
    .double 0.3333333333333333
.LC1_6:
    .double 0.16666666666666666
.LC5_6:
    .double 0.8333333333333334
.LC7_6:
    .double 1.1666666666666667
.LC11_6:
    .double 1.8333333333333333
.LC_EPS:
    .double 1.0e-36
.LC_ONE:
    .double 1.0
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6

    .section .note.GNU-stack,"",@progbits
