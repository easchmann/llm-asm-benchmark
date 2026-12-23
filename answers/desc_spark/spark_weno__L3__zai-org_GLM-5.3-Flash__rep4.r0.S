/*
 * spark_weno : fifth-order WENO-Z face reconstruction with a flatness
 * based hybridization and density/pressure floors.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * System V AMD64: n=%rdi  q=%rsi  flat=%rdx  smalldens=%xmm0
 *                 smallpres=%xmm1  qm=%rcx  qp=%r8
 */
    .text
    .globl spark_weno
    .type  spark_weno, @function
spark_weno:
    /* persist the floor values for the whole call */
    movaps %xmm0, %xmm14                    /* smalldens  */
    movaps %xmm1, %xmm15                    /* smallpres  */

    /* r10 = qm + 56*n  (end of output) */
    mov    %rdi, %r10
    shl    $3, %r10
    sub    %rdi, %r10                       /* 7*n     */
    shl    $3, %r10                         /* 56*n    */
    add    %rcx, %r10

.Lcell:                                     /* ---- per cell i ---- */
    movsd  (%rdx), %xmm13                   /* flat[i]   */
    add    $8, %rdx
    xor    %r9d, %r9d                       /* r9 = 8*v (byte offset of variable) */

.Lvar:                                      /* ---- per variable v ---- */
    /* s0..s4 = variable v of cells i-2..i+2 */
    movsd  (%rsi,%r9), %xmm0                /* s0 */
    movsd  56(%rsi,%r9), %xmm1              /* s1 */
    movsd  112(%rsi,%r9), %xmm2             /* s2 */
    movsd  168(%rsi,%r9), %xmm3             /* s3 */
    movsd  224(%rsi,%r9), %xmm4             /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd  %xmm1, %xmm5
    mulsd  two(%rip), %xmm5                 /* 2*s1 */
    movsd  %xmm0, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm2, %xmm6                     /* e1 = s0-2s1+s2 */
    movsd  %xmm2, %xmm7
    mulsd  three(%rip), %xmm7               /* 3*s2 */
    movsd  %xmm1, %xmm8
    mulsd  four(%rip), %xmm8                /* 4*s1 */
    movsd  %xmm0, %xmm9
    subsd  %xmm8, %xmm9
    addsd  %xmm7, %xmm9                     /* f1 = s0-4s1+3s2 */
    mulsd  %xmm6, %xmm6
    mulsd  t13(%rip), %xmm6
    mulsd  %xmm9, %xmm9
    mulsd  quarter(%rip), %xmm9
    addsd  %xmm9, %xmm6                     /* b1 */
    movsd  %xmm6, %xmm10                    /* keep b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd  %xmm2, %xmm11
    mulsd  two(%rip), %xmm11                /* 2*s2 */
    movsd  %xmm1, %xmm12
    subsd  %xmm11, %xmm12
    addsd  %xmm3, %xmm12                    /* e2 */
    movsd  %xmm1, %xmm5
    subsd  %xmm3, %xmm5                     /* f2 = s1-s3 */
    mulsd  %xmm12, %xmm12
    mulsd  t13(%rip), %xmm12
    mulsd  %xmm5, %xmm5
    mulsd  quarter(%rip), %xmm5
    addsd  %xmm5, %xmm12                    /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd  %xmm3, %xmm5
    mulsd  two(%rip), %xmm5                 /* 2*s3 */
    movsd  %xmm2, %xmm6                     /* (b1 already saved in xmm10) */
    subsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6                     /* e3 */
    movsd  %xmm3, %xmm7
    mulsd  four(%rip), %xmm7                /* 4*s3 */
    movsd  %xmm2, %xmm8
    mulsd  three(%rip), %xmm8               /* 3*s2 */
    subsd  %xmm7, %xmm8
    addsd  %xmm4, %xmm8                     /* f3 */
    mulsd  %xmm6, %xmm6
    mulsd  t13(%rip), %xmm6
    mulsd  %xmm8, %xmm8
    mulsd  quarter(%rip), %xmm8
    addsd  %xmm8, %xmm6                     /* b3 */

    /* tau = |b1-b3| ; ck = 1 + tau/(bk + 1e-36) */
    movsd  %xmm10, %xmm7
    subsd  %xmm6, %xmm7
    andpd  absmask(%rip), %xmm7             /* tau */

    movsd  %xmm10, %xmm8
    addsd  eps36(%rip), %xmm8
    movsd  %xmm7, %xmm5
    divsd  %xmm8, %xmm5
    addsd  one(%rip), %xmm5                 /* c1 */

    movsd  %xmm12, %xmm8
    addsd  eps36(%rip), %xmm8
    movsd  %xmm7, %xmm9
    divsd  %xmm8, %xmm9
    addsd  one(%rip), %xmm9                 /* c2 */

    movsd  %xmm6, %xmm8
    addsd  eps36(%rip), %xmm8
    divsd  %xmm8, %xmm7
    addsd  one(%rip), %xmm7                 /* c3 */

    /* candidates (r = right face, l = left face) */
    /* r1 = (2s0 - 7s1 + 11s2)/6 */
    movsd  %xmm0, %xmm8
    mulsd  two(%rip), %xmm8
    movsd  %xmm1, %xmm10
    mulsd  seven(%rip), %xmm10
    movsd  %xmm2, %xmm11
    mulsd  eleven(%rip), %xmm11
    subsd  %xmm10, %xmm8
    addsd  %xmm11, %xmm8
    mulsd  sixinv(%rip), %xmm8
    /* l1 = (-s0 + 5s1 + 2s2)/6 */
    movsd  %xmm1, %xmm10
    mulsd  five(%rip), %xmm10
    movsd  %xmm2, %xmm11
    mulsd  two(%rip), %xmm11
    subsd  %xmm0, %xmm10
    addsd  %xmm11, %xmm10
    mulsd  sixinv(%rip), %xmm10
    /* r2 = (-s1 + 5s2 + 2s3)/6 */
    movsd  %xmm2, %xmm11
    mulsd  five(%rip), %xmm11
    movsd  %xmm3, %xmm12
    mulsd  two(%rip), %xmm12
    subsd  %xmm1, %xmm11
    addsd  %xmm12, %xmm11
    mulsd  sixinv(%rip), %xmm11
    /* l2 = (2s1 + 5s2 - s3)/6 */
    movsd  %xmm1, %xmm12
    mulsd  two(%rip), %xmm12
    movsd  %xmm2, %xmm0
    mulsd  five(%rip), %xmm0
    addsd  %xmm0, %xmm12
    subsd  %xmm3, %xmm12
    mulsd  sixinv(%rip), %xmm12
    /* r3 = (2s2 + 5s3 - s4)/6 */
    movsd  %xmm2, %xmm0
    mulsd  two(%rip), %xmm0
    movsd  %xmm3, %xmm1
    mulsd  five(%rip), %xmm1
    addsd  %xmm1, %xmm0
    subsd  %xmm4, %xmm0
    mulsd  sixinv(%rip), %xmm0
    /* l3 = (11s2 - 7s3 + 2s4)/6 */
    movsd  %xmm2, %xmm1
    mulsd  eleven(%rip), %xmm1
    mulsd  seven(%rip), %xmm3               /* 7*s3 (raw s3 no longer needed) */
    subsd  %xmm3, %xmm1
    mulsd  two(%rip), %xmm4
    addsd  %xmm4, %xmm1
    mulsd  sixinv(%rip), %xmm1

    /* right face: value = (0.1c1*r1 + 0.6c2*r2 + 0.3c3*r3)
                             / (0.1c1 + 0.6c2 + 0.3c3) */
    movsd  %xmm9, %xmm4
    mulsd  p6(%rip), %xmm4                  /* W2 = 0.6*c2 */
    movsd  %xmm5, %xmm3
    mulsd  p1(%rip), %xmm3                  /* A = 0.1*c1 */
    movsd  %xmm7, %xmm6
    mulsd  p3(%rip), %xmm6                  /* B = 0.3*c3 */
    mulsd  %xmm3, %xmm8                     /* A*r1 */
    movsd  %xmm11, %xmm9
    mulsd  %xmm4, %xmm9                     /* W2*r2 */
    mulsd  %xmm6, %xmm0                     /* B*r3 */
    addsd  %xmm9, %xmm8
    addsd  %xmm0, %xmm8                     /* numerator */
    addsd  %xmm4, %xmm3
    addsd  %xmm6, %xmm3                     /* denominator */
    divsd  %xmm3, %xmm8                     /* right face value */

    /* left face: value = (0.3c1*l1 + 0.6c2*l2 + 0.1c3*l3)
                            / (0.3c1 + 0.6c2 + 0.1c3) */
    movsd  %xmm5, %xmm3
    mulsd  p3(%rip), %xmm3                  /* A' = 0.3*c1 */
    movsd  %xmm7, %xmm6
    mulsd  p1(%rip), %xmm6                  /* B' = 0.1*c3 */
    mulsd  %xmm3, %xmm10                    /* A'*l1 */
    movsd  %xmm12, %xmm9
    mulsd  %xmm4, %xmm9                     /* W2*l2 */
    mulsd  %xmm6, %xmm1                     /* B'*l3 */
    addsd  %xmm9, %xmm10
    addsd  %xmm1, %xmm10                    /* numerator */
    addsd  %xmm4, %xmm3
    addsd  %xmm6, %xmm3                     /* denominator */
    divsd  %xmm3, %xmm10                    /* left face value */

    /* mix with cell value: face = f*face + (1-f)*s2 */
    movsd  one(%rip), %xmm0
    subsd  %xmm13, %xmm0                    /* 1 - f */
    movsd  %xmm2, %xmm9
    mulsd  %xmm0, %xmm9                     /* (1-f)*s2 */
    mulsd  %xmm13, %xmm8                    /* f*right */
    addsd  %xmm9, %xmm8
    mulsd  %xmm13, %xmm10                   /* f*left */
    addsd  %xmm9, %xmm10

    /* limiter: if (right-s2)*(s2-left) <= 0 -> both faces = s2 */
    movsd  %xmm8, %xmm3
    subsd  %xmm2, %xmm3                     /* right - s2 */
    movsd  %xmm2, %xmm4
    subsd  %xmm10, %xmm4                    /* s2 - left */
    mulsd  %xmm4, %xmm3
    comisd zero(%rip), %xmm3
    ja 1f
    movsd  %xmm2, %xmm8
    movsd  %xmm2, %xmm10
1:
    movsd  %xmm10, (%rcx,%r9)               /* qm[7*i+v] */
    movsd  %xmm8,  (%r8,%r9)                /* qp[7*i+v] */

    add    $8, %r9
    cmp    $56, %r9
    jb     .Lvar

    /* all 7 variables done: apply density and pressure floors */
    movsd  (%rcx), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%rcx)                    /* qm density */
    movsd  (%r8), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%r8)                     /* qp density */
    movsd  32(%rcx), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%rcx)                  /* qm pressure */
    movsd  32(%r8), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%r8)                   /* qp pressure */

    add    $56, %rsi
    add    $56, %rcx
    add    $56, %r8
    cmp    %r10, %rcx
    jb     .Lcell
    ret

    .section .rodata
    .align 16
absmask: .quad 0x7fffffffffffffff, 0
two:     .double 2.0
three:   .double 3.0
four:    .double 4.0
five:    .double 5.0
seven:   .double 7.0
eleven:  .double 11.0
t13:     .double 1.0833333333333333      /* 13/12 */
quarter: .double 0.25
sixinv:  .double 0.16666666666666666     /* 1/6   */
eps36:   .double 1e-36
one:     .double 1.0
p1:      .double 0.1
p3:      .double 0.3
p6:      .double 0.6
zero:    .double 0.0

    .size spark_weno, .-spark_weno
