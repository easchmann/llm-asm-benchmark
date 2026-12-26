.globl spark_weno
.text

/*
void spark_weno(long n, const double *q, const double *flat,
                double smalldens, double smallpres, double *qm, double *qp)
- rdi = n
- rsi = q
- rdx = flat
- xmm0 = smalldens
- xmm1 = smallpres
- rcx = qm
- r8  = qp
*/

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $256, %rsp

    /* Save callee-saved registers */
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)

    /* Save XMM6-XMM15 */
    movsd   %xmm6, -48(%rbp)
    movsd   %xmm7, -56(%rbp)
    movsd   %xmm8, -64(%rbp)
    movsd   %xmm9, -72(%rbp)
    movsd   %xmm10, -80(%rbp)
    movsd   %xmm11, -88(%rbp)
    movsd   %xmm12, -96(%rbp)
    movsd   %xmm13, -104(%rbp)
    movsd   %xmm14, -112(%rbp)
    movsd   %xmm15, -120(%rbp)

    /* Store smalldens and smallpres */
    movsd   %xmm0, -128(%rbp)
    movsd   %xmm1, -136(%rbp)

    /* Save n and pointers */
    movq    %rdi, %r15          /* n */
    movq    %rsi, %r13          /* q */
    movq    %rdx, %r14          /* flat */
    movq    %rcx, %r12          /* qm */
    movq    %r8, %rbx           /* qp */

    xorq    %r9, %r9            /* i = 0 */

.Louter_loop:
    cmpq    %r15, %r9
    jge     .Ldone

    /* load flat[i] */
    movsd   (%r14,%r9,8), %xmm15

    /* Inner loop over v = 0..6 */
    xorq    %r10, %r10          /* v = 0 */

.Linner_loop:
    cmpq    $7, %r10
    jge     .Lpost_inner

    /* compute base address q + 112 + 56*i + 8*v */
    movq    %r9, %r11
    imulq   $56, %r11, %r11
    leaq    (%r13,%r11,1), %r11
    addq    $112, %r11
    leaq    (%r11,%r10,8), %r11  /* r11 = &q[7*(i+2)+v] (for v=0) */

    /* load s0..s4 */
    movsd   -112(%r11), %xmm0   /* s0 = Q(i-2,v) */
    movsd   -56(%r11),  %xmm1   /* s1 = Q(i-1,v) */
    movsd   0(%r11),   %xmm2    /* s2 = Q(i,v) */
    movsd   56(%r11),  %xmm3    /* s3 = Q(i+1,v) */
    movsd   112(%r11), %xmm4    /* s4 = Q(i+2,v) */

    /* Load constants */
    movsd   .Lc_13_12(%rip), %xmm14
    movsd   .Lc_0_25(%rip), %xmm13
    movsd   .Lc_1e_36(%rip), %xmm12

    /* ---- b1 ---- */
    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc_4_0(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_3_0(%rip), %xmm7
    addsd   %xmm7, %xmm6

    /* b1 = 13/12 * t^2 + 0.25 * u^2 */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   %xmm13, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -144(%rbp)     /* b1 */

    /* ---- b2 ---- */
    /* t = s1 - 2*s2 + s3 */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    /* u = s1 - s3 */
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6

    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   %xmm13, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -152(%rbp)     /* b2 */

    /* ---- b3 ---- */
    /* t = s2 - 2*s3 + s4 */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc_3_0(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_4_0(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6

    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   %xmm13, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -160(%rbp)     /* b3 */

    /* ---- tau = |b1-b3| ---- */
    movsd   -144(%rbp), %xmm0
    subsd   -160(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    movsd   .Lc_0_0(%rip), %xmm2
    comisd  %xmm2, %xmm0
    jae     .Lno_neg
    movsd   %xmm0, %xmm1
    xorpd   .Lc_signbit(%rip), %xmm1
.Lno_neg:
    /* tau in xmm1 */

    /* ---- b1 = 1 + tau/(b1+1e-36) ---- */
    movsd   -144(%rbp), %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    movsd   .Lc_1_0(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -144(%rbp)

    /* ---- b2 = 1 + tau/(b2+1e-36) ---- */
    movsd   -152(%rbp), %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -152(%rbp)

    /* ---- b3 = 1 + tau/(b3+1e-36) ---- */
    movsd   -160(%rbp), %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -160(%rbp)

    /* ---- up ---- */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd   -144(%rbp), %xmm0
    mulsd   .Lc_0_1(%rip), %xmm0
    movsd   %xmm0, -184(%rbp)
    movsd   -152(%rbp), %xmm0
    mulsd   .Lc_0_6(%rip), %xmm0
    movsd   %xmm0, -192(%rbp)
    movsd   -160(%rbp), %xmm0
    mulsd   .Lc_0_3(%rip), %xmm0
    movsd   %xmm0, -200(%rbp)

    /* inv = 1/(a1+a2+a3) */
    movsd   -184(%rbp), %xmm0
    addsd   -192(%rbp), %xmm0
    addsd   -200(%rbp), %xmm0
    movsd   .Lc_1_0(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -208(%rbp)

    /* term1 = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd   -208(%rbp), %xmm0
    mulsd   -184(%rbp), %xmm0
    movsd   %xmm0, %xmm9           /* inv*a1 */

    movsd   -112(%r11), %xmm0
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   .Lc_2_6(%rip), %xmm10

    movsd   -56(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_7_6(%rip), %xmm11
    subsd   %xmm11, %xmm10

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_11_6(%rip), %xmm11
    addsd   %xmm11, %xmm10         /* term1 in xmm10 */

    /* term2 = inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd   -208(%rbp), %xmm0
    mulsd   -192(%rbp), %xmm0
    movsd   %xmm0, %xmm9           /* inv*a2 */

    movsd   -56(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_neg_1_6(%rip), %xmm11

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_5_6(%rip), %xmm12
    addsd   %xmm12, %xmm11

    movsd   56(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_2_6(%rip), %xmm12
    addsd   %xmm12, %xmm11         /* term2 in xmm11 */

    /* term3 = inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4) */
    movsd   -208(%rbp), %xmm0
    mulsd   -200(%rbp), %xmm0
    movsd   %xmm0, %xmm9           /* inv*a3 */

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_2_6(%rip), %xmm12

    movsd   56(%r11), %xmm0
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .Lc_5_6(%rip), %xmm13
    addsd   %xmm13, %xmm12

    movsd   112(%r11), %xmm0
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .Lc_neg_1_6(%rip), %xmm13
    addsd   %xmm13, %xmm12         /* term3 in xmm12 */

    /* up = term1 + term2 + term3 */
    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13

    /* up = f*up + (1-f)*s2 */
    movsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14         /* f*up */
    movsd   .Lc_1_0(%rip), %xmm1
    subsd   %xmm15, %xmm1          /* 1-f */
    movsd   0(%r11), %xmm2
    mulsd   %xmm2, %xmm1           /* (1-f)*s2 */
    addsd   %xmm1, %xmm14
    movsd   %xmm14, -216(%rbp)     /* save up */

    /* ---- um ---- */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movsd   -144(%rbp), %xmm0
    mulsd   .Lc_0_3(%rip), %xmm0
    movsd   %xmm0, -184(%rbp)
    movsd   -152(%rbp), %xmm0
    mulsd   .Lc_0_6(%rip), %xmm0
    movsd   %xmm0, -192(%rbp)
    movsd   -160(%rbp), %xmm0
    mulsd   .Lc_0_1(%rip), %xmm0
    movsd   %xmm0, -200(%rbp)

    /* inv again */
    movsd   -184(%rbp), %xmm0
    addsd   -192(%rbp), %xmm0
    addsd   -200(%rbp), %xmm0
    movsd   .Lc_1_0(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -208(%rbp)

    /* term1 = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) */
    movsd   -208(%rbp), %xmm0
    mulsd   -184(%rbp), %xmm0
    movsd   %xmm0, %xmm9

    movsd   -112(%r11), %xmm0
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   .Lc_neg_1_6(%rip), %xmm10

    movsd   -56(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_5_6(%rip), %xmm11
    addsd   %xmm11, %xmm10

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_2_6(%rip), %xmm11
    addsd   %xmm11, %xmm10         /* term1 in xmm10 */

    /* term2 = inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3) */
    movsd   -208(%rbp), %xmm0
    mulsd   -192(%rbp), %xmm0
    movsd   %xmm0, %xmm9

    movsd   -56(%r11), %xmm0
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   .Lc_2_6(%rip), %xmm11

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_5_6(%rip), %xmm12
    addsd   %xmm12, %xmm11

    movsd   56(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_neg_1_6(%rip), %xmm12
    addsd   %xmm12, %xmm11         /* term2 */

    /* term3 = inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd   -208(%rbp), %xmm0
    mulsd   -200(%rbp), %xmm0
    movsd   %xmm0, %xmm9

    movsd   0(%r11), %xmm0
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lc_11_6(%rip), %xmm12

    movsd   56(%r11), %xmm0
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .Lc_neg_7_6(%rip), %xmm13
    addsd   %xmm13, %xmm12

    movsd   112(%r11), %xmm0
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .Lc_2_6(%rip), %xmm13
    addsd   %xmm13, %xmm12         /* term3 */

    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13         /* um before blending */

    /* um = f*um + (1-f)*s2 */
    movsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    movsd   .Lc_1_0(%rip), %xmm1
    subsd   %xmm15, %xmm1
    movsd   0(%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm14
    movsd   %xmm14, -224(%rbp)    /* save um */

    /* ---- (up-s2)*(s2-um) <= 0 ? ---- */
    movsd   -216(%rbp), %xmm0     /* up */
    movsd   0(%r11), %xmm1        /* s2 */
    subsd   %xmm1, %xmm0          /* up - s2 */
    movsd   %xmm1, %xmm2
    movsd   -224(%rbp), %xmm3     /* um */
    subsd   %xmm3, %xmm2          /* s2 - um */
    mulsd   %xmm2, %xmm0          /* product */
    movsd   .Lc_0_0(%rip), %xmm5
    comisd  %xmm5, %xmm0
    ja      .Lno_clip             /* > 0 -> no clip */

    /* clip: up = s2; um = s2 */
    movsd   0(%r11), %xmm0
    movsd   %xmm0, -216(%rbp)
    movsd   %xmm0, -224(%rbp)

.Lno_clip:

    /* ---- store qp[7*i+v] and qm[7*i+v] ---- */
    movq    %r9, %r11
    imulq   $7, %r11, %r11
    addq    %r10, %r11

    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, (%rbx,%r11,8)

    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, (%r12,%r11,8)

    incq    %r10
    jmp     .Linner_loop

.Lpost_inner:
    /* density / pressure floors for cell i */
    movq    %r9, %r11
    imulq   $7, %r11, %r11

    /* qp density */
    movsd   (%rbx,%r11,8), %xmm0
    movsd   -128(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qp_dens
    movsd   %xmm1, (%rbx,%r11,8)
.Lskip_qp_dens:

    /* qp pressure (offset 4 doubles = 32 bytes) */
    movsd   32(%rbx,%r11,8), %xmm0
    movsd   -136(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qp_pres
    movsd   %xmm1, 32(%rbx,%r11,8)
.Lskip_qp_pres:

    /* qm density */
    movsd   (%r12,%r11,8), %xmm0
    movsd   -128(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qm_dens
    movsd   %xmm1, (%r12,%r11,8)
.Lskip_qm_dens:

    /* qm pressure */
    movsd   32(%r12,%r11,8), %xmm0
    movsd   -136(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qm_pres
    movsd   %xmm1, 32(%r12,%r11,8)
.Lskip_qm_pres:

    incq    %r9
    jmp     .Louter_loop

.Ldone:
    /* restore callee-saved */
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15

    movsd   -48(%rbp), %xmm6
    movsd   -56(%rbp), %xmm7
    movsd   -64(%rbp), %xmm8
    movsd   -72(%rbp), %xmm9
    movsd   -80(%rbp), %xmm10
    movsd   -88(%rbp), %xmm11
    movsd   -96(%rbp), %xmm12
    movsd   -104(%rbp), %xmm13
    movsd   -112(%rbp), %xmm14
    movsd   -120(%rbp), %xmm15

    leave
    ret
.size spark_weno, .-spark_weno

.section .rodata
.align 8
.Lc_13_12:      .double 1.0833333333333333
.Lc_0_25:       .double 0.25
.Lc_1e_36:      .double 1e-36
.Lc_0_0:        .double 0.0
.Lc_1_0:        .double 1.0
.Lc_4_0:        .double 4.0
.Lc_3_0:        .double 3.0
.Lc_0_1:        .double 0.1
.Lc_0_6:        .double 0.6
.Lc_0_3:        .double 0.3
.Lc_2_6:        .double 0.3333333333333333
.Lc_7_6:        .double 1.1666666666666667
.Lc_11_6:       .double 1.8333333333333333
.Lc_neg_1_6:    .double -0.1666666666666667
.Lc_5_6:        .double 0.8333333333333333
.Lc_neg_7_6:    .double -1.1666666666666667
.Lc_signbit:    .quad 0x8000000000000000
