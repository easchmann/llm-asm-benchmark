.globl spark_weno
.type spark_weno, @function

.text
spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r8      /* qp (7th arg) */
    movq    %rcx, %r9          /* qm */

    vmovsd  %xmm0, %xmm14      /* smalldens */
    vmovsd  %xmm1, %xmm15      /* smallpres */

    xorq    %r10, %r10         /* i = 0 */

.Lloop_i:
    cmpq    %rdi, %r10
    jge     .Lend

    vmovsd  (%rdx,%r10,8), %xmm13   /* f */

    xorl    %eax, %eax         /* v = 0 */

.Lloop_v:
    /* compute offsets */
    leaq    (%r10,%r10,2), %r11      /* 3*i */
    leaq    (%r11,%r11,2), %r11      /* 15*i */
    addq    %rax, %r11              /* 15*i+v */
    shlq    $3, %r11                /* byte offset for qm/qp (15*i+v)*8 */
    leaq    (%r9,%r11), %rbx        /* qm + offset */
    leaq    (%r8,%r11), %rcx        /* qp + offset */

    /* q base offset: 56*i + (14+v)*8 = 56*i + 112 + 8*v */
    movq    %r10, %r12
    imulq   $56, %r12, %r12
    leaq    (%rsi,%r12), %r13       /* q + 56*i */
    leaq    112(%r13,%rax,8), %r13  /* q[i] + v */

    leaq    -112(%r13), %r12        /* q[i-2] */
    leaq    -56(%r13), %r14         /* q[i-1] */
    movq    %r13, %r15              /* q[i] */
    leaq    56(%r13), %r11          /* q[i+1] */
    leaq    112(%r13), %r13         /* q[i+2] */

    vmovsd  (%r12), %xmm0   /* s0 */
    vmovsd  (%r14), %xmm1   /* s1 */
    vmovsd  (%r15), %xmm2   /* s2 */
    vmovsd  (%r11), %xmm3   /* s3 */
    vmovsd  (%r13), %xmm4   /* s4 */

    /* t1 = s0 - 2*s1 + s2 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5

    /* u1 = s0 - 4*s1 + 3*s2 */
    vaddsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    /* b1 */
    movsd   .LC13_12(%rip), %xmm8
    vmulsd  %xmm5, %xmm5, %xmm9
    vmulsd  %xmm9, %xmm8, %xmm9
    movsd   .LC25(%rip), %xmm10
    vmulsd  %xmm6, %xmm6, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm8   /* b1 */

    /* t2 = s1 - 2*s2 + s3 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5

    /* u2 = s1 - s3 */
    vsubsd  %xmm3, %xmm1, %xmm6

    /* b2 */
    movsd   .LC13_12(%rip), %xmm9
    vmulsd  %xmm5, %xmm5, %xmm10
    vmulsd  %xmm10, %xmm9, %xmm10
    movsd   .LC25(%rip), %xmm11
    vmulsd  %xmm6, %xmm6, %xmm12
    vmulsd  %xmm12, %xmm11, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm9   /* b2 */

    /* t3 = s2 - 2*s3 + s4 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    /* u3 = 3*s2 - 4*s3 + s4 */
    vaddsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6

    /* b3 */
    movsd   .LC13_12(%rip), %xmm10
    vmulsd  %xmm5, %xmm5, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    movsd   .LC25(%rip), %xmm12
    vmulsd  %xmm6, %xmm6, %xmm13
    vmulsd  %xmm13, %xmm12, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm10  /* b3 */

    /* tau = |b1 - b3| */
    vmovapd %xmm8, %xmm0
    vsubsd  %xmm10, %xmm8, %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0

    /* adjust b1,b2,b3 */
    movsd   .LC1e36(%rip), %xmm11
    vaddsd  %xmm11, %xmm8, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    movsd   .LC1(%rip), %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm8

    vaddsd  %xmm11, %xmm9, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm9

    vaddsd  %xmm11, %xmm10, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm10

    /* a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 */
    movsd   .LC01(%rip), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm12
    movsd   .LC06(%rip), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm13
    movsd   .LC03(%rip), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm14

    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    movsd   .LC1(%rip), %xmm11
    vdivsd  %xmm15, %xmm11, %xmm15

    /* recompute s0..s4 (they are still in xmm0..xmm4) */
    /* term1 up */
    movsd   .LC2_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    movsd   .LCm7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   .LC11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5

    movsd   .LCm1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    movsd   .LC5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6

    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    movsd   .LC5_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    movsd   .LCm1_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7

    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5   /* up_pre */

    movsd   .LC1(%rip), %xmm6
    vsubsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5   /* up_final */

    /* now um */
    movsd   .LC03(%rip), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm12
    movsd   .LC06(%rip), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm13
    movsd   .LC01(%rip), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm14

    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    movsd   .LC1(%rip), %xmm11
    vdivsd  %xmm15, %xmm11, %xmm15

    /* term1 um */
    movsd   .LCm1_6(%rip), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    movsd   .LC5_6(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6

    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    movsd   .LC5_6(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    movsd   .LCm1_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7

    movsd   .LC11_6(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    movsd   .LCm7_6(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    movsd   .LC2_6(%rip), %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8

    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6   /* um_pre */

    movsd   .LC1(%rip), %xmm7
    vsubsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6   /* um_final */

    /* condition (up-s2)*(s2-um) <= 0 */
    vmovsd  %xmm5, %xmm8          /* up_final */
    vmovsd  %xmm6, %xmm9          /* um_final */
    vsubsd  %xmm2, %xmm8, %xmm10  /* up-s2 */
    vsubsd  %xmm9, %xmm2, %xmm11  /* s2-um */
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    vcmplesd %xmm11, %xmm10, %xmm11
    vmovq   %xmm11, %rax
    testq   %rax, %rax
    jz      .Lstore

    /* replace with s2 */
    vmovsd  %xmm2, %xmm8
    vmovsd  %xmm2, %xmm9

.Lstore:
    vmovsd  %xmm8, (%rcx)         /* qp[7*i+v] = up */
    vmovsd  %xmm9, (%rbx)         /* qm[7*i+v] = um */

    incl    %eax
    cmpl    $7, %eax
    jl      .Lloop_v

    /* after v loop: apply clamps for density and pressure */
    /* density index = 0, pressure index = 4 */
    leaq    (%r9,%r10,8), %rbx    /* qm + 7*i*? careful: qm offset = 7*i*8 = 56*i */
    leaq    (%r8,%r10,8), %rcx    /* qp + 56*i */
    /* actually qm[7*i] is at offset 56*i, so we do: */
    imulq   $56, %r10, %r11
    leaq    (%r9,%r11), %rbx
    leaq    (%r8,%r11), %rcx

    /* density */
    vmovsd  (%rcx), %xmm0
    vcomisd %xmm14, %xmm0
    jae     .Ldens_ok_p
    vmovsd  %xmm14, (%rcx)
.Ldens_ok_p:
    vmovsd  (%rbx), %xmm0
    vcomisd %xmm14, %xmm0
    jae     .Ldens_ok_m
    vmovsd  %xmm14, (%rbx)
.Ldens_ok_m:
    /* pressure index 4 */
    vmovsd  32(%rcx), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lpres_ok_p
    vmovsd  %xmm15, 32(%rcx)
.Lpres_ok_p:
    vmovsd  32(%rbx), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lpres_ok_m
    vmovsd  %xmm15, 32(%rbx)
.Lpres_ok_m:

    incq    %r10
    jmp     .Lloop_i

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.LC13_12: .double 1.0833333333333333
.LC25:    .double 0.25
.LC1e36:  .double 1e-36
.LC1:     .double 1.0
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC2_6:   .double 0.3333333333333333
.LC5_6:   .double 0.8333333333333334
.LC11_6:  .double 1.8333333333333333
.LCm1_6:  .double -0.16666666666666666
.LCm7_6:  .double -1.1666666666666667
.Labs_mask: .quad 0x7fffffffffffffff
.size spark_weno, .-spark_weno
