.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $72, %rsp

    /* Save scalars */
    vmovsd %xmm0, -8(%rbp)   /* smalldens */
    vmovsd %xmm1, -16(%rbp)  /* smallpres */

    /* Save n for later */
    movq %rdi, -24(%rbp)

    /* Loop over cells i = 0 .. n-1 */
    xorl %r9d, %r9d                    /* i = 0 */
.Lloop_i:
    cmpq -24(%rbp), %r9
    jge .Lend_loop

    /* Load flat[i] */
    vmovsd (%rdx,%r9,8), %xmm0
    vmovsd %xmm0, -32(%rbp)   /* store f */

    /* offsets:
       base_q = q + 7*(i+2)
       base_qm = qm + 7*i
       base_qp = qp + 7*i
    */
    movq %r9, %r10
    imulq $7, %r10, %r10              /* 7*i */
    movq %r10, %r11
    addq $14, %r11                    /* 7*(i+2) = 7*i + 14 */
    leaq (%rsi,%r11,8), %r12          /* base_q */
    leaq (%rcx,%r10,8), %r13          /* base_qm */
    leaq (%r8,%r10,8), %r14           /* base_qp */

    /* Loop over variable v = 0 .. 6 */
    xorl %r15d, %r15d
.Lloop_v:
    cmpl $7, %r15d
    jge .Lend_v_loop

    /* Gather s0..s4 */
    movq %r12, %rbx
    addq %r15, %rbx
    vmovsd (%rbx), %xmm0             /* s0 */
    vmovsd -8(%rbx), %xmm1           /* s1 */
    vmovsd -16(%rbx), %xmm2          /* s2 */
    vmovsd 8(%rbx), %xmm3            /* s3 */
    vmovsd 16(%rbx), %xmm4           /* s4 */

    /* Compute b1 */
    vmovapd %xmm0, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5       /* 2*s0 */
    vmovapd %xmm1, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6       /* 2*s1 */
    vsubsd %xmm6, %xmm5, %xmm5       /* 2*s0 - 2*s1 */
    vsubsd %xmm2, %xmm5, %xmm5       /* 2*s0 - 2*s1 - s2 */
    vmulsd %xmm5, %xmm5, %xmm5       /* square */
    vmulsd .Lc13_12(%rip), %xmm5, %xmm5  /* 13/12 * square */

    /* second: s0 - 4*s1 + 3*s2 */
    vmulsd .Lc4(%rip), %xmm1, %xmm6  /* 4*s1 */
    movapd %xmm0, %xmm7
    subsd %xmm6, %xmm7               /* s0 - 4*s1 */
    vmulsd .Lc3(%rip), %xmm2, %xmm6  /* 3*s2 */
    addsd %xmm6, %xmm7               /* s0 - 4*s1 + 3*s2 */
    vmulsd %xmm7, %xmm7, %xmm7       /* square */
    vmulsd .Lc1_4(%rip), %xmm7, %xmm7  /* 1/4 * ... */
    addsd %xmm5, %xmm7, %xmm5        /* b1 */

    /* Compute b2 */
    movapd %xmm1, %xmm6
    addsd %xmm6, %xmm6               /* 2*s1 */
    movapd %xmm2, %xmm7
    addsd %xmm7, %xmm7               /* 2*s2 */
    subsd %xmm7, %xmm6               /* 2*s1 - 2*s2 */
    subsd %xmm3, %xmm6               /* 2*s1 - 2*s2 - s3 */
    vmulsd %xmm6, %xmm6, %xmm6       /* square */
    vmulsd .Lc13_12(%rip), %xmm6, %xmm6  /* 13/12 * ... */

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7               /* s1 - s3 */
    vmulsd %xmm7, %xmm7, %xmm7       /* square */
    vmulsd .Lc1_4(%rip), %xmm7, %xmm7  /* 1/4 * ... */
    addsd %xmm6, %xmm7, %xmm6        /* b2 */

    /* Compute b3 */
    movapd %xmm2, %xmm7
    addsd %xmm7, %xmm7               /* 2*s2 */
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8               /* 2*s3 */
    subsd %xmm8, %xmm7               /* 2*s2 - 2*s3 */
    subsd %xmm4, %xmm7               /* 2*s2 - 2*s3 - s4 */
    vmulsd %xmm7, %xmm7, %xmm7       /* square */
    vmulsd .Lc13_12(%rip), %xmm7, %xmm7  /* 13/12 * ... */

    vmulsd .Lc3(%rip), %xmm2, %xmm8  /* 3*s2 */
    vmulsd .Lc4(%rip), %xmm3, %xmm9  /* 4*s3 */
    subsd %xmm9, %xmm8               /* 3*s2 - 4*s3 */
    addsd %xmm4, %xmm8               /* 3*s2 - 4*s3 + s4 */
    vmulsd %xmm8, %xmm8, %xmm8       /* square */
    vmulsd .Lc1_4(%rip), %xmm8, %xmm8  /* 1/4 * ... */
    addsd %xmm7, %xmm8, %xmm7        /* b3 */

    /* tau = |b1 - b3| */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8               /* b1 - b3 */
    andpd .Labs_mask(%rip), %xmm8    /* absolute */

    /* Compute c1, c2, c3 */
    vmovsd .Leps(%rip), %xmm9
    vaddsd %xmm9, %xmm5, %xmm9       /* b1 + eps */
    vdivsd %xmm9, %xmm8, %xmm9       /* tau / (b1+eps) */
    vmovsd .Lc1(%rip), %xmm10
    vaddsd %xmm10, %xmm9, %xmm9      /* c1 = 1 + ... */

    vmovsd .Leps(%rip), %xmm10
    vaddsd %xmm10, %xmm6, %xmm10     /* b2 + eps */
    vdivsd %xmm10, %xmm8, %xmm10     /* tau / (b2+eps) */
    vmovsd .Lc1(%rip), %xmm11
    vaddsd %xmm11, %xmm10, %xmm10    /* c2 */

    vmovsd .Leps(%rip), %xmm11
    vaddsd %xmm11, %xmm7, %xmm11     /* b3 + eps */
    vdivsd %xmm11, %xmm8, %xmm11     /* tau / (b3+eps) */
    vmovsd .Lc1(%rip), %xmm12
    vaddsd %xmm12, %xmm11, %xmm11    /* c3 */

    /* Right face weights: d = (0.1, 0.6, 0.3) */
    vmovsd .Ld_r1(%rip), %xmm12
    vmulsd %xmm12, %xmm9, %xmm12     /* a1 */
    vmovsd .Ld_r2(%rip), %xmm13
    vmulsd %xmm13, %xmm10, %xmm13    /* a2 */
    vmovsd .Ld_r3(%rip), %xmm14
    vmulsd %xmm14, %xmm11, %xmm14    /* a3 */

    movapd %xmm13, %xmm15
    addsd %xmm12, %xmm15             /* a1 + a2 */
    addsd %xmm14, %xmm15             /* sum */

    movapd %xmm12, %xmm16
    divsd %xmm15, %xmm16             /* w1 */
    movapd %xmm13, %xmm17
    divsd %xmm15, %xmm17             /* w2 */
    movapd %xmm14, %xmm13
    divsd %xmm15, %xmm13             /* w3 */

    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6 */
    /* term1 */
    movapd %xmm0, %xmm15
    addsd %xmm15, %xmm15             /* 2*s0 */
    vmulsd .Lc7(%rip), %xmm1, %xmm0  /* 7*s1 */
    subsd %xmm0, %xmm15              /* 2*s0 - 7*s1 */
    vmulsd .Lc11(%rip), %xmm2, %xmm0 /* 11*s2 */
    addsd %xmm0, %xmm15              /* 2*s0 - 7*s1 + 11*s2 */
    vmulsd .Lc1_6(%rip), %xmm15, %xmm15
    vmulsd %xmm16, %xmm15, %xmm15    /* * w1 */

    /* term2 */
    vmulsd .Lc5(%rip), %xmm2, %xmm0  /* 5*s2 */
    movapd %xmm3, %xmm14
    addsd %xmm14, %xmm14             /* 2*s3 */
    addsd %xmm14, %xmm0              /* 5*s2 + 2*s3 */
    subsd %xmm1, %xmm0               /* -s1 + 5*s2 + 2*s3 */
    vmulsd .Lc1_6(%rip), %xmm0, %xmm0
    vmulsd %xmm17, %xmm0, %xmm0      /* * w2 */
    addsd %xmm0, %xmm15              /* r += term2 */

    /* term3 */
    movapd %xmm2, %xmm0
    addsd %xmm0, %xmm0               /* 2*s2 */
    vmulsd .Lc5(%rip), %xmm3, %xmm14 /* 5*s3 */
    addsd %xmm14, %xmm0              /* 2*s2 + 5*s3 */
    subsd %xmm4, %xmm0               /* 2*s2 + 5*s3 - s4 */
    vmulsd .Lc1_6(%rip), %xmm0, %xmm0
    vmulsd %xmm13, %xmm0, %xmm0      /* * w3 */
    addsd %xmm0, %xmm15              /* r */

    /* Left face weights: d = (0.3, 0.6, 0.1) */
    vmovsd .Ld_l1(%rip), %xmm0
    vmulsd %xmm0, %xmm9, %xmm0       /* a1 */
    vmovsd .Ld_l2(%rip), %xmm12
    vmulsd %xmm12, %xmm10, %xmm12    /* a2 */
    vmovsd .Ld_l3(%rip), %xmm13
    vmulsd %xmm13, %xmm11, %xmm13    /* a3 */

    movapd %xmm12, %xmm14
    addsd %xmm0, %xmm14              /* a1 + a2 */
    addsd %xmm13, %xmm14             /* sum */

    movapd %xmm0, %xmm16
    divsd %xmm14, %xmm16             /* w1 */
    movapd %xmm12, %xmm17
    divsd %xmm14, %xmm17             /* w2 */
    movapd %xmm13, %xmm12
    divsd %xmm14, %xmm12             /* w3 */

    /* l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    /* term1 */
    vmulsd .Lc5(%rip), %xmm1, %xmm14 /* 5*s1 */
    movapd %xmm2, %xmm13
    addsd %xmm13, %xmm13             /* 2*s2 */
    addsd %xmm13, %xmm14             /* 5*s1 + 2*s2 */
    subsd %xmm0, %xmm14              /* -s0 + 5*s1 + 2*s2 */
    vmulsd .Lc1_6(%rip), %xmm14, %xmm14
    vmulsd %xmm16, %xmm14, %xmm14    /* * w1 */

    /* term2 */
    movapd %xmm1, %xmm0
    addsd %xmm0, %xmm0               /* 2*s1 */
    vmulsd .Lc5(%rip), %xmm2, %xmm13 /* 5*s2 */
    addsd %xmm13, %xmm0              /* 2*s1 + 5*s2 */
    subsd %xmm3, %xmm0               /* 2*s1 + 5*s2 - s3 */
    vmulsd .Lc1_6(%rip), %xmm0, %xmm0
    vmulsd %xmm17, %xmm0, %xmm0      /* * w2 */
    addsd %xmm0, %xmm14              /* l += term2 */

    /* term3 */
    vmulsd .Lc11(%rip), %xmm2, %xmm0 /* 11*s2 */
    vmulsd .Lc7(%rip), %xmm3, %xmm13 /* 7*s3 */
    subsd %xmm13, %xmm0              /* 11*s2 - 7*s3 */
    movapd %xmm4, %xmm13
    addsd %xmm13, %xmm13             /* 2*s4 */
    addsd %xmm13, %xmm0              /* 11*s2 - 7*s3 + 2*s4 */
    vmulsd .Lc1_6(%rip), %xmm0, %xmm0
    vmulsd %xmm12, %xmm0, %xmm0      /* * w3 */
    addsd %xmm0, %xmm14              /* l */

    /* Blend with flat */
    vmovsd -32(%rbp), %xmm0         /* f */
    movapd %xmm14, %xmm16
    vmulsd %xmm0, %xmm16, %xmm16    /* f*l */
    movapd .Lc1(%rip), %xmm1
    subsd %xmm0, %xmm1              /* 1-f */
    movapd %xmm2, %xmm13
    vmulsd %xmm1, %xmm13, %xmm13    /* (1-f)*s2 */
    addsd %xmm13, %xmm16            /* l final */

    movapd %xmm15, %xmm13
    vmulsd %xmm0, %xmm13, %xmm13    /* f*r */
    movapd %xmm2, %xmm17
    vmulsd %xmm1, %xmm17, %xmm17    /* (1-f)*s2 */
    addsd %xmm17, %xmm13            /* r final */

    /* (r-s2)*(s2-l) <= 0 */
    movapd %xmm13, %xmm0
    subsd %xmm2, %xmm0              /* r-s2 */
    movapd %xmm2, %xmm1
    subsd %xmm16, %xmm1             /* s2-l */
    vmulsd %xmm1, %xmm0, %xmm0      /* product */
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    ja .Lno_clamp
    movapd %xmm2, %xmm13
    movapd %xmm2, %xmm16
.Lno_clamp:

    /* Store to qp */
    movq %r14, %rax
    addq %r15, %rax
    vmovsd %xmm13, (%rax)
    /* Store to qm */
    movq %r13, %rax
    addq %r15, %rax
    vmovsd %xmm16, (%rax)

    incq %r15
    jmp .Lloop_v
.Lend_v_loop:

    /* Density limit (v=0) */
    movq %r13, %rax
    vmovsd (%rax), %xmm0
    vmovsd -8(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    jae .Ldens_ok
    vmovsd %xmm1, (%rax)
.Ldens_ok:
    movq %r14, %rax
    vmovsd (%rax), %xmm0
    vmovsd -8(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    jae .Ldens_ok2
    vmovsd %xmm1, (%rax)
.Ldens_ok2:

    /* Pressure limit (v=4) */
    movq %r13, %rax
    addq $32, %rax
    vmovsd (%rax), %xmm0
    vmovsd -16(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    jae .Lpres_ok
    vmovsd %xmm1, (%rax)
.Lpres_ok:
    movq %r14, %rax
    addq $32, %rax
    vmovsd (%rax), %xmm0
    vmovsd -16(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    jae .Lpres_ok2
    vmovsd %xmm1, (%rax)
.Lpres_ok2:

    incq %r9
    jmp .Lloop_i
.Lend_loop:

    vzeroupper
    addq $72, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.Lfunc_end:
.size spark_weno, .Lfunc_end - spark_weno

.section .rodata
.align 16
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Lc1_6:   .double 0.16666666666666666
.Lc1:     .double 1.0
.Lc3:     .double 3.0
.Lc4:     .double 4.0
.Lc5:     .double 5.0
.Lc7:     .double 7.0
.Lc11:    .double 11.0
.Leps:    .double 1e-36
.Labs_mask: .quad 0x7fffffffffffffff
.Ld_r1: .double 0.1
.Ld_r2: .double 0.6
.Ld_r3: .double 0.3
.Ld_l1: .double 0.3
.Ld_l2: .double 0.6
.Ld_l3: .double 0.1
