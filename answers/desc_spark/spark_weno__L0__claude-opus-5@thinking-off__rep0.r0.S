    .text
    .globl spark_weno
    .type spark_weno, @function

/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8  = qp
 */

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    /* save callee-saved regs we use */
    pushq   %rbx

    /* q points at cell -2 already (q[7*(i+2)+v] with base q) */
    /* set up pointers:
     *   r9  = &Q(i-2,0) = q + 7*i*8 = q + 56*i
     *   rsi stays as base, we advance r9
     */
    movq    %rsi, %r9           /* r9 = &Q(i-2, 0) for i = 0 */
    xorq    %r10, %r10          /* r10 = i */
    movq    %rdi, %r11          /* r11 = n */

    /* constants into registers that persist */
    vmovsd  %xmm0, %xmm0, %xmm14    /* smalldens */
    vmovsd  %xmm1, %xmm1, %xmm15    /* smallpres */

.Louter:
    /* f = flat[i] */
    vmovsd  (%rdx), %xmm13           /* f */
    vmovsd  .LC_one(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12   /* 1 - f */

    xorl    %ebx, %ebx               /* v = 0 */

.Linner:
    /* load s0..s4 : stride 7*8 = 56 bytes */
    vmovsd  (%r9,%rbx,8), %xmm0              /* s0 */
    vmovsd  56(%r9,%rbx,8), %xmm1            /* s1 */
    vmovsd  112(%r9,%rbx,8), %xmm2           /* s2 */
    vmovsd  168(%r9,%rbx,8), %xmm3           /* s3 */
    vmovsd  224(%r9,%rbx,8), %xmm4           /* s4 */

    /* ---- b1 ---- */
    /* t = s0 - 2*s1 + s2 */
    vaddsd  %xmm1, %xmm1, %xmm5         /* 2*s1 */
    vsubsd  %xmm5, %xmm0, %xmm5         /* s0 - 2*s1 */
    vaddsd  %xmm2, %xmm5, %xmm5         /* t */
    vmulsd  %xmm5, %xmm5, %xmm5         /* t*t */
    /* u = s0 - 4*s1 + 3*s2 */
    vmovsd  .LC_four(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6         /* 4*s1 */
    vsubsd  %xmm6, %xmm0, %xmm6         /* s0 - 4*s1 */
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7         /* 3*s2 */
    vaddsd  %xmm7, %xmm6, %xmm6         /* u */
    vmulsd  %xmm6, %xmm6, %xmm6         /* u*u */
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8         /* b1 */

    /* ---- b2 ---- */
    /* t = s1 - 2*s2 + s3 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    /* u = s1 - s3 */
    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9         /* b2 */

    /* ---- b3 ---- */
    /* t = s2 - 2*s3 + s4 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    /* u = 3*s2 - 4*s3 + s4 */
    vmovsd  .LC_three(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6         /* 3*s2 */
    vmovsd  .LC_four(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7         /* 4*s3 */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6         /* u */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10        /* b3 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .LC_absmask(%rip), %xmm11, %xmm11   /* tau */

    /* b1 = 1 + tau/(b1+1e-36) etc. */
    vmovsd  .LC_eps(%rip), %xmm7
    vmovsd  .LC_one(%rip), %xmm6

    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8         /* b1 */

    vaddsd  %xmm7, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9         /* b2 */

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10       /* b3 */

    /* polynomial reconstructions (shared between up and um) */
    /* p1u = 2/6*s0 - 7/6*s1 + 11/6*s2 */
    vmovsd  .LC_2_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_m7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5         /* xmm5 = p1u */

    /* p2u = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    vmovsd  .LC_m1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_2_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6         /* xmm6 = p2u */

    /* p3u = 2/6*s2 + 5/6*s3 - 1/6*s4 */
    vmovsd  .LC_2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  .LC_5_6(%rip), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  .LC_m1_6(%rip), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7         /* xmm7 = p3u */

    /* ---- up ---- */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    vmulsd  .LC_0_1(%rip), %xmm8, %xmm0     /* a1 */
    vmulsd  .LC_0_6(%rip), %xmm9, %xmm1     /* a2 */
    vmulsd  .LC_0_3(%rip), %xmm10, %xmm4    /* a3 */
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  .LC_one(%rip), %xmm2
    vdivsd  %xmm3, %xmm2, %xmm3             /* inv */
    /* up = inv*a1*p1u + inv*a2*p2u + inv*a3*p3u */
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0             /* up (raw) */

    /* up = f*up + (1-f)*s2 */
    vmovsd  112(%r9,%rbx,8), %xmm2           /* s2 */
    vmulsd  %xmm13, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             /* up */

    /* ---- um ---- */
    /* reload s0, s1, s3, s4 */
    vmovsd  (%r9,%rbx,8), %xmm5              /* s0 */
    vmovsd  56(%r9,%rbx,8), %xmm6            /* s1 */
    vmovsd  168(%r9,%rbx,8), %xmm7           /* s3 */
    vmovsd  224(%r9,%rbx,8), %xmm11          /* s4 */

    /* p1d = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    vmovsd  .LC_m1_6(%rip), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  .LC_5_6(%rip), %xmm3
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  .LC_2_6(%rip), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1         /* xmm1 = p1d */

    /* p2d = 2/6*s1 + 5/6*s2 - 1/6*s3 */
    vmovsd  .LC_2_6(%rip), %xmm3
    vmulsd  %xmm6, %xmm3, %xmm3
    vmovsd  .LC_5_6(%rip), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  .LC_m1_6(%rip), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3         /* xmm3 = p2d */

    /* p3d = 11/6*s2 - 7/6*s3 + 2/6*s4 */
    vmovsd  .LC_11_6(%rip), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  .LC_m7_6(%rip), %xmm5
    vmulsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .LC_2_6(%rip), %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4         /* xmm4 = p3d */

    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    vmulsd  .LC_0_3(%rip), %xmm8, %xmm5     /* a1 */
    vmulsd  .LC_0_6(%rip), %xmm9, %xmm6     /* a2 */
    vmulsd  .LC_0_1(%rip), %xmm10, %xmm7    /* a3 */
    vaddsd  %xmm6, %xmm5, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11
    vmovsd  .LC_one(%rip), %xmm10
    vdivsd  %xmm11, %xmm10, %xmm11          /* inv */

    vmulsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm11, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm11, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5             /* um (raw) */

    /* um = f*um + (1-f)*s2 */
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5             /* um */

    /* monotonicity: if ((up - s2) * (s2 - um)) <= 0 -> up = um = s2 */
    vsubsd  %xmm2, %xmm0, %xmm3             /* up - s2 */
    vsubsd  %xmm5, %xmm2, %xmm4             /* s2 - um */
    vmulsd  %xmm4, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    /* mask = (prod > 0) ? all ones : 0 ; NaN product -> compare false -> clamp */
    vcmpltsd %xmm3, %xmm4, %xmm3            /* 0 < prod */
    vblendvpd %xmm3, %xmm0, %xmm2, %xmm0    /* up */
    vblendvpd %xmm3, %xmm5, %xmm2, %xmm5    /* um */

    /* store */
    vmovsd  %xmm0, (%r8,%rbx,8)             /* qp[7*i+v] */
    vmovsd  %xmm5, (%rcx,%rbx,8)            /* qm[7*i+v] */

    incq    %rbx
    cmpq    $7, %rbx
    jne     .Linner

    /* floors: DENS = 0, PRES = 4 */
    vmovsd  (%r8), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    vmovsd  32(%r8), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r8)

    vmovsd  (%rcx), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  32(%rcx), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rcx)

    /* advance */
    addq    $56, %r9
    addq    $56, %r8
    addq    $56, %rcx
    addq    $8, %rdx
    incq    %r10
    cmpq    %r11, %r10
    jne     .Louter

    popq    %rbx
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .double 1.0
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
.LC_quarter:
    .double 0.25
.LC_13_12:
    .double 1.0833333333333333
.LC_eps:
    .double 1e-36
.LC_2_6:
    .double 0.3333333333333333
.LC_m7_6:
    .double -1.1666666666666667
.LC_11_6:
    .double 1.8333333333333333
.LC_m1_6:
    .double -0.16666666666666666
.LC_5_6:
    .double 0.8333333333333333
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6
    .section .note.GNU-stack,"",@progbits
