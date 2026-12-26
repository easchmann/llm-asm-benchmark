    .text
    .globl spark_weno
    .type   spark_weno, @function

/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q      (points at cell -2; cell i at q + 7*8*(i+2))
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8  = qp
 */

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* keep smalldens / smallpres in xmm14 / xmm15 */
    movapd  %xmm0, %xmm14
    movapd  %xmm1, %xmm15

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* q base (cell -2) */
    movq    %rdx, %r14          /* flat */
    movq    %rcx, %rbx          /* qm */
    movq    %r8,  %rbp          /* qp */

    xorq    %r15, %r15          /* i = 0 */

.Lcell_loop:
    /* f = flat[i] */
    movsd   (%r14,%r15,8), %xmm13           /* xmm13 = f */

    /* r9 = &q[7*i]  (that is cell i-2 variable 0) */
    movq    %r15, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9

    /* r10 = &qm[7*i], r11 = &qp[7*i] */
    movq    %r15, %rax
    imulq   $56, %rax, %rax
    leaq    (%rbx,%rax), %r10
    leaq    (%rbp,%rax), %r11

    xorq    %rcx, %rcx          /* v = 0 */

.Lvar_loop:
    /* load s0..s4 : stride 56 bytes */
    movsd   0(%r9,%rcx,8),   %xmm0          /* s0 */
    movsd   56(%r9,%rcx,8),  %xmm1          /* s1 */
    movsd   112(%r9,%rcx,8), %xmm2          /* s2 */
    movsd   168(%r9,%rcx,8), %xmm3          /* s3 */
    movsd   224(%r9,%rcx,8), %xmm4          /* s4 */

    /* ---------- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---------- */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5                    /* 2*s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6                    /* t = s0-2s1+s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .LC13_12(%rip), %xmm6

    movapd  %xmm1, %xmm7
    mulsd   .LC4(%rip), %xmm7               /* 4*s1 */
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm7
    mulsd   .LC3(%rip), %xmm7               /* 3*s2 */
    addsd   %xmm7, %xmm8                    /* u = s0-4s1+3s2 */
    mulsd   %xmm8, %xmm8
    mulsd   .LCq(%rip), %xmm8               /* 1/4 */
    addsd   %xmm8, %xmm6                    /* xmm6 = b1 */

    /* ---------- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---------- */
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC13_12(%rip), %xmm7

    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LCq(%rip), %xmm8
    addsd   %xmm8, %xmm7                    /* xmm7 = b2 */

    /* ---------- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---------- */
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm8
    subsd   %xmm5, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC13_12(%rip), %xmm8

    movapd  %xmm2, %xmm9
    mulsd   .LC3(%rip), %xmm9
    movapd  %xmm3, %xmm5
    mulsd   .LC4(%rip), %xmm5
    subsd   %xmm5, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LCq(%rip), %xmm9
    addsd   %xmm9, %xmm8                    /* xmm8 = b3 */

    /* ---------- tau = |b1 - b3| ---------- */
    movapd  %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .LCabs(%rip), %xmm9             /* tau */

    /* ---------- ck = 1 + tau/(bk + 1e-36) ---------- */
    movsd   .LCeps(%rip), %xmm5
    movsd   .LCone(%rip), %xmm10

    addsd   %xmm5, %xmm6                    /* b1+eps */
    movapd  %xmm9, %xmm11
    divsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm11                  /* xmm11 = c1 */

    addsd   %xmm5, %xmm7
    movapd  %xmm9, %xmm12
    divsd   %xmm7, %xmm12
    addsd   %xmm10, %xmm12                  /* xmm12 = c2 */

    addsd   %xmm5, %xmm8
    divsd   %xmm8, %xmm9
    addsd   %xmm10, %xmm9                   /* xmm9  = c3 */

    /*
     * Register use now:
     *  xmm0..xmm4 = s0..s4
     *  xmm11 = c1, xmm12 = c2, xmm9 = c3
     *  xmm13 = f, xmm14 = smalldens, xmm15 = smallpres
     * Free: xmm5, xmm6, xmm7, xmm8, xmm10
     */

    /* ---------- polynomial reconstructions ---------- */
    /* p1r = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm0, %xmm5
    addsd   %xmm5, %xmm5                    /* 2 s0 */
    movapd  %xmm1, %xmm6
    mulsd   .LC7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LCs(%rip), %xmm5               /* xmm5 = p1r */

    /* p2r = (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm2, %xmm6
    mulsd   .LC5(%rip), %xmm6
    subsd   %xmm1, %xmm6
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .LCs(%rip), %xmm6               /* xmm6 = p2r */

    /* p3r = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .LC5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   .LCs(%rip), %xmm7               /* xmm7 = p3r */

    /* ---- right face weights: d = (0.1, 0.6, 0.3) ---- */
    movapd  %xmm11, %xmm8
    mulsd   .LCd1(%rip), %xmm8              /* a1 = 0.1*c1 */
    movapd  %xmm12, %xmm10
    mulsd   .LCd2(%rip), %xmm10             /* a2 = 0.6*c2 */
    mulsd   %xmm8, %xmm5                    /* a1*p1r */
    mulsd   %xmm10, %xmm6                   /* a2*p2r */
    addsd   %xmm10, %xmm8                   /* a1+a2 */
    addsd   %xmm6, %xmm5                    /* a1 p1 + a2 p2 */
    movapd  %xmm9, %xmm10
    mulsd   .LCd3(%rip), %xmm10             /* a3 = 0.3*c3 */
    mulsd   %xmm10, %xmm7
    addsd   %xmm10, %xmm8                   /* sum a */
    addsd   %xmm7, %xmm5                    /* numerator */
    divsd   %xmm8, %xmm5                    /* xmm5 = r (raw) */

    /* ---------- left face polys ---------- */
    /* p1l = (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm1, %xmm6
    mulsd   .LC5(%rip), %xmm6
    subsd   %xmm0, %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .LCs(%rip), %xmm6               /* xmm6 = p1l */

    /* p2l = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm2, %xmm8
    mulsd   .LC5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   .LCs(%rip), %xmm7               /* xmm7 = p2l */

    /* p3l = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm2, %xmm8
    mulsd   .LC11(%rip), %xmm8
    movapd  %xmm3, %xmm10
    mulsd   .LC7(%rip), %xmm10
    subsd   %xmm10, %xmm8
    movapd  %xmm4, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm8
    mulsd   .LCs(%rip), %xmm8               /* xmm8 = p3l */

    /* ---- left face weights: d = (0.3, 0.6, 0.1) ---- */
    mulsd   .LCd3(%rip), %xmm11             /* a1 = 0.3*c1 */
    mulsd   .LCd2(%rip), %xmm12             /* a2 = 0.6*c2 */
    mulsd   .LCd1(%rip), %xmm9              /* a3 = 0.1*c3 */
    mulsd   %xmm11, %xmm6
    mulsd   %xmm12, %xmm7
    mulsd   %xmm9,  %xmm8
    addsd   %xmm12, %xmm11
    addsd   %xmm9,  %xmm11                  /* sum a */
    addsd   %xmm7,  %xmm6
    addsd   %xmm8,  %xmm6
    divsd   %xmm11, %xmm6                   /* xmm6 = l (raw) */

    /* ---------- flattening: x <- f*x + (1-f)*s2 ---------- */
    movsd   .LCone(%rip), %xmm10
    subsd   %xmm13, %xmm10                  /* 1-f */
    movapd  %xmm2, %xmm7
    mulsd   %xmm10, %xmm7                   /* (1-f)*s2 */
    mulsd   %xmm13, %xmm5
    addsd   %xmm7, %xmm5                    /* r */
    mulsd   %xmm13, %xmm6
    addsd   %xmm7, %xmm6                    /* l */

    /* ---------- monotonicity check: (r-s2)*(s2-l) <= 0 -> both = s2 ---------- */
    movapd  %xmm5, %xmm8
    subsd   %xmm2, %xmm8                    /* r - s2 */
    movapd  %xmm2, %xmm9
    subsd   %xmm6, %xmm9                    /* s2 - l */
    mulsd   %xmm9, %xmm8                    /* product */
    xorpd   %xmm10, %xmm10
    cmplesd %xmm10, %xmm8                   /* mask = (prod <= 0) ? all1 : 0
                                               (also all1 if NaN?  no: unordered -> false) */
    /* select: if mask then s2 else value */
    movapd  %xmm8, %xmm9
    andpd   %xmm2, %xmm9                    /* mask & s2 */
    andnpd  %xmm5, %xmm8                    /* ~mask & r */
    orpd    %xmm9, %xmm8                    /* xmm8 = final r */

    movapd  %xmm9, %xmm7                    /* mask & s2 (reuse) */
    /* rebuild mask for l */
    movapd  %xmm5, %xmm9
    /* recompute mask cheaply: we still need it; redo comparison */
    movapd  %xmm5, %xmm10
    subsd   %xmm2, %xmm10
    movapd  %xmm2, %xmm11
    subsd   %xmm6, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm12, %xmm12
    cmplesd %xmm12, %xmm10                  /* mask again */
    movapd  %xmm10, %xmm11
    andnpd  %xmm6, %xmm11                   /* ~mask & l */
    andpd   %xmm2, %xmm10                   /* mask & s2 */
    orpd    %xmm10, %xmm11                  /* xmm11 = final l */

    /* store */
    movsd   %xmm8,  (%r11,%rcx,8)           /* qp */
    movsd   %xmm11, (%r10,%rcx,8)           /* qm */

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lvar_loop

    /* ---------- floors: density (v=0), pressure (v=4) ---------- */
    movsd   (%r10), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r10)
    movsd   (%r11), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r11)

    movsd   32(%r10), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r10)
    movsd   32(%r11), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r11)

    incq    %r15
    cmpq    %r12, %r15
    jl      .Lcell_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LCone:
    .double 1.0
.LC3:
    .double 3.0
.LC4:
    .double 4.0
.LC5:
    .double 5.0
.LC7:
    .double 7.0
.LC11:
    .double 11.0
.LCq:
    .double 0.25
.LCs:
    .double 0.16666666666666666
.LC13_12:
    .double 1.0833333333333333
.LCeps:
    .double 1.0e-36
.LCd1:
    .double 0.1
.LCd2:
    .double 0.6
.LCd3:
    .double 0.3
