/* spark_weno: fifth-order WENO-Z face reconstruction, x86-64 SysV, GNU as.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Register use on entry:  rdi=n, rsi=q, rdx=flat, xmm0=smalldens,
 *                         xmm1=smallpres, rcx=qm, r8=qp
 *
 * Loop state:
 *   rbx = q  + 56*i   (stencil base, cell i-2 = q[7*i + 0])
 *   r13 = qm + 56*i
 *   r14 = qp + 56*i
 *   r9  = flat + 8*i
 *   r11 = variable index v (0..6)
 *   rax = rbx + 8*v   (address of s0 for variable v)
 *   s_k = 56*k(%rax)
 *   xmm14 = smalldens, xmm15 = smallpres
 */

    .text
    .globl spark_weno
    .type  spark_weno, @function

spark_weno:
    pushq %rbx
    pushq %r13
    pushq %r14

    movapd %xmm0, %xmm14          /* smalldens */
    movapd %xmm1, %xmm15          /* smallpres */
    movq   %rsi, %rbx
    movq   %rcx, %r13
    movq   %r8,  %r14
    movq   %rdx, %r9

.Lcell:
    testq %rdi, %rdi
    jle   .Ldone
    xorl  %r11d, %r11d

.Lvar:
    leaq  (%rbx,%r11,8), %rax

    /* s0..s4 -> xmm1..xmm5 */
    movsd    (%rax), %xmm1
    movsd  56(%rax), %xmm2
    movsd 112(%rax), %xmm3
    movsd 168(%rax), %xmm4
    movsd 224(%rax), %xmm5

    /* ---- b1 = 13/12 a^2 + 1/4 b^2 ---- */
    movapd %xmm2, %xmm6
    addsd  %xmm2, %xmm6            /* 2 s1 */
    movapd %xmm1, %xmm7
    subsd  %xmm6, %xmm7            /* s0 - 2 s1 */
    addsd  %xmm3, %xmm7            /* a = s0 - 2 s1 + s2 */
    mulsd  %xmm7, %xmm7
    mulsd  .LK13(%rip), %xmm7      /* 13/12 a^2 */
    movapd %xmm3, %xmm8
    mulsd  .LC3(%rip), %xmm8       /* 3 s2 */
    movapd %xmm2, %xmm9
    mulsd  .LC4(%rip), %xmm9       /* 4 s1 */
    subsd  %xmm9, %xmm8
    addsd  %xmm1, %xmm8            /* b = s0 - 4 s1 + 3 s2 */
    mulsd  %xmm8, %xmm8
    mulsd  .LQ(%rip), %xmm8        /* 1/4 b^2 */
    addsd  %xmm8, %xmm7            /* b1 in xmm7 */

    /* ---- b2 = 13/12 c^2 + 1/4 d^2 ---- */
    movapd %xmm3, %xmm6
    addsd  %xmm3, %xmm6            /* 2 s2 */
    movapd %xmm2, %xmm8
    subsd  %xmm6, %xmm8
    addsd  %xmm4, %xmm8            /* c = s1 - 2 s2 + s3 */
    mulsd  %xmm8, %xmm8
    mulsd  .LK13(%rip), %xmm8
    movapd %xmm2, %xmm9
    subsd  %xmm4, %xmm9            /* d = s1 - s3 */
    mulsd  %xmm9, %xmm9
    mulsd  .LQ(%rip), %xmm9
    addsd  %xmm9, %xmm8            /* b2 in xmm8 */

    /* ---- b3 = 13/12 e^2 + 1/4 f^2 ---- */
    movapd %xmm4, %xmm6
    addsd  %xmm4, %xmm6            /* 2 s3 */
    movapd %xmm3, %xmm9
    subsd  %xmm6, %xmm9
    addsd  %xmm5, %xmm9            /* e = s2 - 2 s3 + s4 */
    mulsd  %xmm9, %xmm9
    mulsd  .LK13(%rip), %xmm9
    movapd %xmm3, %xmm10
    mulsd  .LC3(%rip), %xmm10      /* 3 s2 */
    movapd %xmm4, %xmm6
    mulsd  .LC4(%rip), %xmm6       /* 4 s3 */
    subsd  %xmm6, %xmm10
    addsd  %xmm5, %xmm10           /* f = 3 s2 - 4 s3 + s4 */
    mulsd  %xmm10, %xmm10
    mulsd  .LQ(%rip), %xmm10
    addsd  %xmm10, %xmm9           /* b3 in xmm9 */

    /* ---- tau = |b1 - b3| ---- */
    movapd %xmm7, %xmm10
    subsd  %xmm9, %xmm10           /* b1 - b3 */
    movapd %xmm9, %xmm11
    subsd  %xmm7, %xmm11           /* b3 - b1 */
    maxsd  %xmm11, %xmm10          /* tau in xmm10 */

    /* ---- c_k = 1 + tau / (b_k + 1e-36) ---- */
    movapd %xmm7, %xmm11
    addsd  .LEPS(%rip), %xmm11
    movapd %xmm10, %xmm0
    divsd  %xmm11, %xmm0
    addsd  .LC1(%rip), %xmm0       /* c1 */

    movapd %xmm8, %xmm11
    addsd  .LEPS(%rip), %xmm11
    movapd %xmm10, %xmm1
    divsd  %xmm11, %xmm1
    addsd  .LC1(%rip), %xmm1       /* c2 */

    movapd %xmm9, %xmm11
    addsd  .LEPS(%rip), %xmm11
    movapd %xmm10, %xmm2
    divsd  %xmm11, %xmm2
    addsd  .LC1(%rip), %xmm2       /* c3 */

    /* ================= right face ================= */
    /* weights wr = (0.1 c1, 0.6 c2, 0.3 c3) */
    movapd %xmm0, %xmm3
    mulsd  .LC01(%rip), %xmm3
    movapd %xmm1, %xmm4
    mulsd  .LC06(%rip), %xmm4
    movapd %xmm2, %xmm5
    mulsd  .LC03(%rip), %xmm5

    /* xmm6 = sum of right weights */
    movapd %xmm3, %xmm6
    addsd  %xmm4, %xmm6
    addsd  %xmm5, %xmm6

    xorpd  %xmm7, %xmm7            /* numerator accumulator */

    /* N_r0 = 2 s0 - 7 s1 + 11 s2 */
    movsd 112(%rax), %xmm8
    mulsd  .LC11(%rip), %xmm8
    movsd    (%rax), %xmm9
    mulsd  .LC2(%rip), %xmm9
    addsd  %xmm9, %xmm8
    movsd  56(%rax), %xmm9
    mulsd  .LC7(%rip), %xmm9
    subsd  %xmm9, %xmm8
    mulsd  %xmm3, %xmm8
    addsd  %xmm8, %xmm7

    /* N_r1 = -s1 + 5 s2 + 2 s3 */
    movsd 112(%rax), %xmm8
    mulsd  .LC5(%rip), %xmm8
    movsd 168(%rax), %xmm9
    mulsd  .LC2(%rip), %xmm9
    addsd  %xmm9, %xmm8
    movsd  56(%rax), %xmm9
    subsd  %xmm9, %xmm8
    mulsd  %xmm4, %xmm8
    addsd  %xmm8, %xmm7

    /* N_r2 = 2 s2 + 5 s3 - s4 */
    movsd 112(%rax), %xmm8
    mulsd  .LC2(%rip), %xmm8
    movsd 168(%rax), %xmm9
    mulsd  .LC5(%rip), %xmm9
    addsd  %xmm9, %xmm8
    movsd 224(%rax), %xmm9
    subsd  %xmm9, %xmm8
    mulsd  %xmm5, %xmm8
    addsd  %xmm8, %xmm7

    /* right = NR / (6 * sumW) in xmm7 */
    mulsd  .LC6(%rip), %xmm6
    divsd  %xmm6, %xmm7

    /* ================= left face ================= */
    /* weights wl = (0.3 c1, 0.6 c2, 0.1 c3) */
    movapd %xmm0, %xmm3
    mulsd  .LC03(%rip), %xmm3
    movapd %xmm1, %xmm4
    mulsd  .LC06(%rip), %xmm4
    movapd %xmm2, %xmm5
    mulsd  .LC01(%rip), %xmm5

    movapd %xmm3, %xmm6
    addsd  %xmm4, %xmm6
    addsd  %xmm5, %xmm6
    mulsd  .LC6(%rip), %xmm6

    xorpd  %xmm10, %xmm10          /* numerator accumulator */

    /* N_l0 = -s0 + 5 s1 + 2 s2 */
    movsd  56(%rax), %xmm8
    mulsd  .LC5(%rip), %xmm8
    movsd 112(%rax), %xmm9
    mulsd  .LC2(%rip), %xmm9
    addsd  %xmm9, %xmm8
    movsd    (%rax), %xmm9
    subsd  %xmm9, %xmm8
    mulsd  %xmm3, %xmm8
    addsd  %xmm8, %xmm10

    /* N_l1 = 2 s1 + 5 s2 - s3 */
    movsd  56(%rax), %xmm8
    mulsd  .LC2(%rip), %xmm8
    movsd 112(%rax), %xmm9
    mulsd  .LC5(%rip), %xmm9
    addsd  %xmm9, %xmm8
    movsd 168(%rax), %xmm9
    subsd  %xmm9, %xmm8
    mulsd  %xmm4, %xmm8
    addsd  %xmm8, %xmm10

    /* N_l2 = 11 s2 - 7 s3 + 2 s4 */
    movsd 112(%rax), %xmm8
    mulsd  .LC11(%rip), %xmm8
    movsd 168(%rax), %xmm9
    mulsd  .LC7(%rip), %xmm9
    subsd  %xmm9, %xmm8
    movsd 224(%rax), %xmm9
    mulsd  .LC2(%rip), %xmm9
    addsd  %xmm9, %xmm8
    mulsd  %xmm5, %xmm8
    addsd  %xmm8, %xmm10

    divsd  %xmm6, %xmm10           /* left in xmm10 */

    /* ================= mix with cell value ================= */
    movsd  (%r9), %xmm8            /* flat[i] */
    movsd  .LC1(%rip), %xmm11
    subsd  %xmm8, %xmm11           /* 1 - flat[i] */
    movsd 112(%rax), %xmm12        /* s2 */

    mulsd  %xmm8, %xmm7
    movapd %xmm12, %xmm9
    mulsd  %xmm11, %xmm9
    addsd  %xmm9, %xmm7            /* right */

    mulsd  %xmm8, %xmm10
    movapd %xmm12, %xmm9
    mulsd  %xmm11, %xmm9
    addsd  %xmm9, %xmm10           /* left */

    /* ================= monotonicity limiter ================= */
    /* product = (right - s2) * (s2 - left) */
    movapd %xmm7, %xmm9
    subsd  %xmm12, %xmm9           /* right - s2 */
    movapd %xmm12, %xmm11
    subsd  %xmm10, %xmm11          /* s2 - left */
    mulsd  %xmm11, %xmm9
    xorpd  %xmm11, %xmm11
    ucomisd %xmm11, %xmm9
    jp     .Lkeep                  /* unordered: keep */
    ja     .Lkeep                  /* product > 0: keep */
    movapd %xmm12, %xmm7           /* product <= 0: both = s2 */
    movapd %xmm12, %xmm10
.Lkeep:

    /* ---- store qm[7i+v], qp[7i+v] ---- */
    movsd %xmm10, (%r13,%r11,8)
    movsd %xmm7,  (%r14,%r11,8)

    incq  %r11
    cmpq  $7, %r11
    jb    .Lvar

    /* ---- floors on density (index 0) and pressure (index 4) ---- */
    movsd    (%r13), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%r13)
    movsd  32(%r13), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%r13)

    movsd    (%r14), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%r14)
    movsd  32(%r14), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%r14)

    /* advance to next cell */
    addq  $56, %rbx
    addq  $56, %r13
    addq  $56, %r14
    addq  $8,  %r9
    decq  %rdi
    jmp   .Lcell

.Ldone:
    popq  %r14
    popq  %r13
    popq  %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.LK13:  .double 1.0833333333333333   /* 13/12 */
.LQ:    .double 0.25
.LEPS:  .double 1e-36
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6

    .section .note.GNU-stack,"",@progbits
