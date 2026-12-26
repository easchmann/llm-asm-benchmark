    .text
    .globl spark_weno
    .type   spark_weno, @function

// void spark_weno(long n, const double *q, const double *flat,
//                 double smalldens, double smallpres,
//                 double *qm, double *qp)
// rdi=n  rsi=q  rdx=flat  xmm0=smalldens  xmm1=smallpres  rcx=qm  r8=qp

spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                   // [rsp]=f, [rsp+8]=1-f

    vmovsd  %xmm0, %xmm0, %xmm14        // smalldens
    vmovsd  %xmm1, %xmm1, %xmm15        // smallpres

    movq    %rsi, %r9                   // q
    movq    %rdx, %r10                  // flat
    movq    %rcx, %r11                  // qm
    movq    %r8,  %rbx                  // qp
    xorl    %r12d, %r12d                // i

.Lcell:
    vmovsd  (%r10,%r12,8), %xmm0        // f
    vmovsd  .LC_one(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1         // 1-f
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)

    movq    %r12, %rax
    imulq   $56, %rax, %rax
    leaq    (%r9,%rax), %r14            // address of q[7*i]
    leaq    (%r11,%rax), %r15           // address of qm[7*i]
    leaq    (%rbx,%rax), %r13           // address of qp[7*i]

    xorl    %ebp, %ebp                  // v

.Lvar:
    vmovsd    (%r14,%rbp,8), %xmm0      // s0
    vmovsd  56(%r14,%rbp,8), %xmm1      // s1
    vmovsd 112(%r14,%rbp,8), %xmm2      // s2
    vmovsd 168(%r14,%rbp,8), %xmm3      // s3
    vmovsd 224(%r14,%rbp,8), %xmm4      // s4

    // ---------------- b1 ----------------
    vaddsd  %xmm1, %xmm1, %xmm5         // 2*s1
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5         // s0-2*s1+s2
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5

    vmovsd  .LC_4(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6         // 4*s1
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7         // 3*s2
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5         // xmm5 = b1

    // ---------------- b2 ----------------
    vaddsd  %xmm2, %xmm2, %xmm6         // 2*s2
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7         // s1-s3
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6         // xmm6 = b2

    // ---------------- b3 ----------------
    vaddsd  %xmm3, %xmm3, %xmm7         // 2*s3
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7

    vmovsd  .LC_3(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8         // 3*s2
    vmovsd  .LC_4(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9         // 4*s3
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_quarter(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7         // xmm7 = b3

    // ---------------- tau, c1..c3 ----------------
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LC_absmask(%rip), %xmm8, %xmm8     // tau

    vmovsd  .LC_eps(%rip), %xmm9
    vmovsd  .LC_one(%rip), %xmm10

    vaddsd  %xmm9, %xmm5, %xmm5
    vdivsd  %xmm5, %xmm8, %xmm5
    vaddsd  %xmm10, %xmm5, %xmm5        // c1
    vaddsd  %xmm9, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm8, %xmm6
    vaddsd  %xmm10, %xmm6, %xmm6        // c2
    vaddsd  %xmm9, %xmm7, %xmm7
    vdivsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm10, %xmm7, %xmm7        // c3

    // ---------------- stencil polynomials ----------------
    // pR1 = (2*s0 - 7*s1 + 11*s2)/6      in xmm8
    vaddsd  %xmm0, %xmm0, %xmm8
    vmovsd  .LC_7(%rip), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vmovsd  .LC_11(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .LC_sixth(%rip), %xmm8, %xmm8

    // pR2 = (-s1 + 5*s2 + 2*s3)/6       in xmm9
    vmovsd  .LC_5(%rip), %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vsubsd  %xmm1, %xmm9, %xmm9
    vaddsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm3, %xmm9, %xmm9
    vmulsd  .LC_sixth(%rip), %xmm9, %xmm9

    // pR3 = (2*s2 + 5*s3 - s4)/6        in xmm10
    vaddsd  %xmm2, %xmm2, %xmm10
    vmovsd  .LC_5(%rip), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vsubsd  %xmm4, %xmm10, %xmm10
    vmulsd  .LC_sixth(%rip), %xmm10, %xmm10

    // pL1 = (-s0 + 5*s1 + 2*s2)/6       in xmm11
    vmovsd  .LC_5(%rip), %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vsubsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm2, %xmm11, %xmm11
    vmulsd  .LC_sixth(%rip), %xmm11, %xmm11

    // pL2 = (2*s1 + 5*s2 - s3)/6        in xmm12
    vaddsd  %xmm1, %xmm1, %xmm12
    vmovsd  .LC_5(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  .LC_sixth(%rip), %xmm12, %xmm12

    // pL3 = (11*s2 - 7*s3 + 2*s4)/6     in xmm13
    vmovsd  .LC_11(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .LC_7(%rip), %xmm0          // s0 no longer needed
    vmulsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm0, %xmm13, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vmulsd  .LC_sixth(%rip), %xmm13, %xmm13

    // save pL1, pL2 to stack; pL3 stays in xmm13
    vmovsd  %xmm11, 16(%rsp)
    vmovsd  %xmm12, 24(%rsp)

    // ---------------- right face ----------------
    vmulsd  .LC_p1(%rip), %xmm5, %xmm0      // a1 = 0.1*c1
    vmulsd  .LC_p6(%rip), %xmm6, %xmm1      // a2 = 0.6*c2
    vmulsd  .LC_p3(%rip), %xmm7, %xmm3      // a3 = 0.3*c3
    vaddsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4             // sum
    vmulsd  %xmm8, %xmm0, %xmm0             // a1*pR1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0             // raw r

    // ---------------- left face ----------------
    vmulsd  .LC_p3(%rip), %xmm5, %xmm1      // a1 = 0.3*c1
    vmulsd  .LC_p6(%rip), %xmm6, %xmm3      // a2 = 0.6*c2
    vmulsd  .LC_p1(%rip), %xmm7, %xmm4      // a3 = 0.1*c3
    vaddsd  %xmm3, %xmm1, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5             // sum
    vmulsd  16(%rsp), %xmm1, %xmm1          // a1*pL1
    vmulsd  24(%rsp), %xmm3, %xmm3          // a2*pL2
    vmulsd  %xmm13, %xmm4, %xmm4            // a3*pL3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm5, %xmm1, %xmm1             // raw l

    // ---------------- flattening ----------------
    // r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2
    vmovsd  (%rsp), %xmm6                   // f
    vmovsd  8(%rsp), %xmm7                  // 1-f
    vmulsd  %xmm7, %xmm2, %xmm7             // (1-f)*s2
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0             // r
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1             // l

    // ---------------- monotonicity check ----------------
    // if (r - s2)*(s2 - l) <= 0 then r = s2 and l = s2
    vsubsd  %xmm2, %xmm0, %xmm3             // r - s2
    vsubsd  %xmm1, %xmm2, %xmm4             // s2 - l
    vmulsd  %xmm4, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vcmplesd %xmm4, %xmm3, %xmm3            // mask = (prod <= 0)
    vblendvpd %xmm3, %xmm2, %xmm0, %xmm0    // r
    vblendvpd %xmm3, %xmm2, %xmm1, %xmm1    // l

    vmovsd  %xmm0, (%r13,%rbp,8)            // qp[7*i+v]
    vmovsd  %xmm1, (%r15,%rbp,8)            // qm[7*i+v]

    incq    %rbp
    cmpq    $7, %rbp
    jb      .Lvar

    // ---------------- floors ----------------
    vmovsd  (%r13), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    vmovsd  32(%r13), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r13)

    vmovsd  (%r15), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    vmovsd  32(%r15), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r15)

    incq    %r12
    cmpq    %rdi, %r12
    jb      .Lcell

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.LC_one:        .double 1.0
.LC_2:          .double 2.0
.LC_3:          .double 3.0
.LC_4:          .double 4.0
.LC_5:          .double 5.0
.LC_7:          .double 7.0
.LC_11:         .double 11.0
.LC_quarter:    .double 0.25
.LC_sixth:      .double 0.16666666666666666
.LC_13_12:      .double 1.0833333333333333
.LC_eps:        .double 1e-36
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6
