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
    subq $64, %rsp

    /* Save scalars */
    vmovsd %xmm0, -8(%rbp)   /* smalldens */
    vmovsd %xmm1, -16(%rbp)  /* smallpres */

    /* Loop over cells i = 0 .. n-1 */
    xorl %r9d, %r9d                    /* i = 0 */
.Lloop_i:
    cmpq %rdi, %r9
    jge .Lend_loop

    /* Load flat[i] */
    vmovsd (%rdx,%r9,8), %xmm0
    vmovsd %xmm0, -24(%rbp)   /* store f */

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
    vaddpd %xmm5, %xmm5, %xmm5       /* 2*s0 */
    vmovapd %xmm1, %xmm6
    vaddpd %xmm6, %xmm6, %xmm6       /* 2*s1 */
    vsubpd %xmm6, %xmm5, %xmm5       /* 2*s0 - 2*s1 */
    vsubpd %xmm2, %xmm5, %xmm5       /* 2*s0 - 2*s1 - s2 */
    vmulpd %xmm5, %xmm5, %xmm5       /* square */
    vmovapd .Lc13_12(%rip), %xmm6
    vmulpd %xmm6, %xmm5, %xmm5       /* 13/12 * square */

    /* second: s0 - 4*s1 + 3*s2 */
    vmovapd .Lc4(%rip), %xmm6
    vmulpd %xmm6, %xmm1, %xmm6       /* 4*s1 */
    vmovapd %xmm0, %xmm7
    vsubpd %xmm6, %xmm7, %xmm7       /* s0 - 4*s1 */
    vmovapd .Lc3(%rip), %xmm6
    vmulpd %xmm6, %xmm2, %xmm6       /* 3*s2 */
    vaddpd %xmm6, %xmm7, %xmm7       /* s0 - 4*s1 + 3*s2 */
    vmulpd %xmm7, %xmm7, %xmm7       /* square */
    vmovapd .Lc1_4(%rip), %xmm6
    vmulpd %xmm6, %xmm7, %xmm7       /* 1/4 * ... */
    vaddpd %xmm5, %xmm7, %xmm5       /* b1 */

    /* Compute b2 */
    vmovapd %xmm1, %xmm6
    vaddpd %xmm6, %xmm6, %xmm6       /* 2*s1 */
    vmovapd %xmm2, %xmm7
    vaddpd %xmm7, %xmm7, %xmm7       /* 2*s2 */
    vsubpd %xmm7, %xmm6, %xmm6       /* 2*s1 - 2*s2 */
    vsubpd %xmm3, %xmm6, %xmm6       /* 2*s1 - 2*s2 - s3 */
    vmulpd %xmm6, %xmm6, %xmm6       /* square */
    vmovapd .Lc13_12(%rip), %xmm7
    vmulpd %xmm7, %xmm6, %xmm6       /* 13/12 * ... */

    vmovapd %xmm1, %xmm7
    vsubpd %xmm3, %xmm7, %xmm7       /* s1 - s3 */
    vmulpd %xmm7, %xmm7, %xmm7       /* square */
    vmovapd .Lc1_4(%rip), %xmm8
    vmulpd %xmm8, %xmm7, %xmm7       /* 1/4 * ... */
    vaddpd %xmm6, %xmm7, %xmm6       /* b2 */

    /* Compute b3 */
    vmovapd %xmm2, %xmm7
    vaddpd %xmm7, %xmm7, %xmm7       /* 2*s2 */
    vmovapd %xmm3, %xmm8
    vaddpd %xmm8, %xmm8, %xmm8       /* 2*s3 */
    vsubpd %xmm8, %xmm7, %xmm7       /* 2*s2 - 2*s3 */
    vsubpd %xmm4, %xmm7, %xmm7       /* 2*s2 - 2*s3 - s4 */
    vmulpd %xmm7, %xmm7, %xmm7       /* square */
    vmovapd .Lc13_12(%rip), %xmm8
    vmulpd %xmm8, %xmm7, %xmm7       /* 13/12 * ... */

    /* 3*s2 - 4*s3 + s4 */
    vmovapd .Lc3(%rip), %xmm8
    vmulpd %xmm8, %xmm2, %xmm8       /* 3*s2 */
    vmovapd .Lc4(%rip), %xmm9
    vmulpd %xmm9, %xmm3, %xmm9       /* 4*s3 */
    vsubpd %xmm9, %xmm8, %xmm8       /* 3*s2 - 4*s3 */
    vaddpd %xmm4, %xmm8, %xmm8       /* 3*s2 - 4*s3 + s4 */
    vmulpd %xmm8, %xmm8, %xmm8       /* square */
    vmovapd .Lc1_4(%rip), %xmm9
    vmulpd %xmm9, %xmm8, %xmm8       /* 1/4 * ... */
    vaddpd %xmm7, %xmm8, %xmm7       /* b3 */

    /* tau = |b1 - b3| */
    vmovapd %xmm5, %xmm8
    vsubpd %xmm7, %xmm8, %xmm8       /* b1 - b3 */
    vandpd .Labs_mask(%rip), %xmm8, %xmm8  /* absolute */

    /* Compute c1, c2, c3 */
    vmovapd .Leps(%rip), %xmm9
    vaddpd %xmm9, %xmm5, %xmm9       /* b1 + eps */
    vdivpd %xmm9, %xmm8, %xmm9       /* tau / (b1+eps) */
    vmovapd .Lc1(%rip), %xmm10
    vaddpd %xmm10, %xmm9, %xmm9      /* c1 = 1 + ... */

    vmovapd .Leps(%rip), %xmm10
    vaddpd %xmm10, %xmm6, %xmm10     /* b2 + eps */
    vdivpd %xmm10, %xmm8, %xmm10     /* tau / (b2+eps) */
    vmovapd .Lc1(%rip), %xmm11
    vaddpd %xmm11, %xmm10, %xmm10    /* c2 */

    vmovapd .Leps(%rip), %xmm11
    vaddpd %xmm11, %xmm7, %xmm11     /* b3 + eps */
    vdivpd %xmm11, %xmm8, %xmm11     /* tau / (b3+eps) */
    vmovapd .Lc1(%rip), %xmm12
    vaddpd %xmm12, %xmm11, %xmm11    /* c3 */

    /* Right face weights: d = (0.1, 0.6, 0.3) */
    vmovsd .Ld_r1(%rip), %xmm12
    vmulpd %xmm12, %xmm9, %xmm12     /* a1 */
    vmovsd .Ld_r2(%rip), %xmm13
    vmulpd %xmm13, %xmm10, %xmm13    /* a2 */
    vmovsd .Ld_r3(%rip), %xmm14
    vmulpd %xmm14, %xmm11, %xmm14    /* a3 */

    vaddpd %xmm13, %xmm12, %xmm15    /* a1 + a2 */
    vaddpd %xmm14, %xmm15, %xmm15    /* sum */

    vdivpd %xmm15, %xmm12, %xmm12    /* w1 */
    vdivpd %xmm15, %xmm13, %xmm13    /* w2 */
    vdivpd %xmm15, %xmm14, %xmm14    /* w3 */

    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6 */
    /* term1 */
    vmovapd %xmm0, %xmm15
    vaddpd %xmm15, %xmm15, %xmm15   /* 2*s0 */
    vmovapd .Lc7(%rip), %xmm0
    vmulpd %xmm0, %xmm1, %xmm0      /* 7*s1 */
    vsubpd %xmm0, %xmm15, %xmm15    /* 2*s0 - 7*s1 */
    vmovapd .Lc11(%rip), %xmm0
    vmulpd %xmm0, %xmm2, %xmm0      /* 11*s2 */
    vaddpd %xmm0, %xmm15, %xmm15    /* 2*s0 - 7*s1 + 11*s2 */
    vmovapd .Lc1_6(%rip), %xmm0
    vmulpd %xmm0, %xmm15, %xmm15    /* /6 */
    vmulpd %xmm12, %xmm15, %xmm15   /* * w1 */

    /* term2 */
    vmovapd .Lc5(%rip), %xmm0
    vmulpd %xmm0, %xmm2, %xmm0      /* 5*s2 */
    vmovapd %xmm3, %xmm16
    vaddpd %xmm16, %xmm16, %xmm16   /* 2*s3 */
    vaddpd %xmm16, %xmm0, %xmm0     /* 5*s2 + 2*s3 */
    vsubpd %xmm1, %xmm0, %xmm0      /* -s1 + 5*s2 + 2*s3 */
    vmovapd .Lc1_6(%rip), %xmm16
    vmulpd %xmm16, %xmm0, %xmm0     /* /6 */
    vmulpd %xmm13, %xmm0, %xmm0     /* * w2 */
    vaddpd %xmm0, %xmm15, %xmm15    /* r += term2 */

    /* term3 */
    vmovapd %xmm2, %xmm0
    vaddpd %xmm0, %xmm0, %xmm0      /* 2*s2 */
    vmovapd .Lc5(%rip), %xmm16
    vmulpd %xmm16, %xmm3, %xmm16    /* 5*s3 */
    vaddpd %xmm16, %xmm0, %xmm0     /* 2*s2 + 5*s3 */
    vsubpd %xmm4, %xmm0, %xmm0      /* 2*s2 + 5*s3 - s4 */
    vmovapd .Lc1_6(%rip), %xmm16
    vmulpd %xmm16, %xmm0, %xmm0     /* /6 */
    vmulpd %xmm14, %xmm0, %xmm0     /* * w3 */
    vaddpd %xmm0, %xmm15, %xmm15    /* r */

    /* Left face weights: d = (0.3, 0.6, 0.1) */
    vmovsd .Ld_l1(%rip), %xmm0
    vmulpd %xmm0, %xmm9, %xmm0      /* a1 */
    vmovsd .Ld_l2(%rip), %xmm12
    vmulpd %xmm12, %xmm10, %xmm12   /* a2 */
    vmovsd .Ld_l3(%rip), %xmm13
    vmulpd %xmm13, %xmm11, %xmm13   /* a3 */

    vaddpd %xmm12, %xmm0, %xmm14    /* a1 + a2 */
    vaddpd %xmm13, %xmm14, %xmm14   /* sum */

    vdivpd %xmm14, %xmm0, %xmm0     /* w1 */
    vdivpd %xmm14, %xmm12, %xmm12   /* w2 */
    vdivpd %xmm14, %xmm13, %xmm13   /* w3 */

    /* l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    /* term1 */
    vmovapd .Lc5(%rip), %xmm14
    vmulpd %xmm14, %xmm1, %xmm14    /* 5*s1 */
    vmovapd %xmm2, %xmm16
    vaddpd %xmm16, %xmm16, %xmm16   /* 2*s2 */
    vaddpd %xmm16, %xmm14, %xmm14   /* 5*s1 + 2*s2 */
    vsubpd %xmm0, %xmm14, %xmm14    /* -s0 + 5*s1 + 2*s2 */
    vmovapd .Lc1_6(%rip), %xmm16
    vmulpd %xmm16, %xmm14, %xmm14   /* /6 */
    vmulpd %xmm0, %xmm14, %xmm14    /* * w1 */

    /* term2 */
    vmovapd %xmm1, %xmm0
    vaddpd %xmm0, %xmm0, %xmm0      /* 2*s1 */
    vmovapd .Lc5(%rip), %xmm16
    vmulpd %xmm16, %xmm2, %xmm16    /* 5*s2 */
    vaddpd %xmm16, %xmm0, %xmm0     /* 2*s1 + 5*s2 */
    vsubpd %xmm3, %xmm0, %xmm0      /* 2*s1 + 5*s2 - s3 */
    vmovapd .Lc1_6(%rip), %xmm16
    vmulpd %xmm16, %xmm0, %xmm0     /* /6 */
    vmulpd %xmm12, %xmm0, %xmm0     /* * w2 */
    vaddpd %xmm0, %xmm14, %xmm14    /* l += term2 */

    /* term3 */
    vmovapd .Lc11(%rip), %xmm0
    vmulpd %xmm0, %xmm2, %xmm0      /* 11*s2 */
    vmovapd .Lc7(%rip), %xmm16
    vmulpd %xmm16, %xmm3, %xmm16    /* 7*s3 */
    vsubpd %xmm16, %xmm0, %xmm0     /* 11*s2 - 7*s3 */
    vmovapd %xmm4, %xmm16
    vaddpd %xmm16, %xmm16, %xmm16   /* 2*s4 */
    vaddpd %xmm16, %xmm0, %xmm0     /* 11*s2 - 7*s3 + 2*s4 */
    vmovapd .Lc1_6(%rip), %xmm16
    vmulpd %xmm16, %xmm0, %xmm0     /* /6 */
    vmulpd %xmm13, %xmm0, %xmm0     /* * w3 */
    vaddpd %xmm0, %xmm14, %xmm14    /* l */

    /* Blend with flat */
    vmovsd -24(%rbp), %xmm0         /* f */
    vmovapd %xmm14, %xmm16
    vmulpd %xmm0, %xmm16, %xmm16    /* f*l */
    vmovapd .Lc1(%rip), %xmm1
    vsubpd %xmm0, %xmm1, %xmm1      /* 1-f */
    vmovapd %xmm2, %xmm13
    vmulpd %xmm1, %xmm13, %xmm13    /* (1-f)*s2 */
    vaddpd %xmm13, %xmm16, %xmm16   /* l final */

    vmovapd %xmm15, %xmm13
    vmulpd %xmm0, %xmm13, %xmm13    /* f*r */
    vmovapd %xmm2, %xmm17
    vmulpd %xmm1, %xmm17, %xmm17    /* (1-f)*s2 */
    vaddpd %xmm17, %xmm13, %xmm13   /* r final */

    /* (r-s2)*(s2-l) <= 0 */
    vmovapd %xmm13, %xmm0
    vsubpd %xmm2, %xmm0, %xmm0      /* r-s2 */
    vmovapd %xmm2, %xmm1
    vsubpd %xmm16, %xmm1, %xmm1     /* s2-l */
    vmulpd %xmm1, %xmm0, %xmm0      /* product */
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    ja .Lno_clamp
    vmovapd %xmm2, %xmm13
    vmovapd %xmm2, %xmm16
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
    addq $64, %rsp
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
.align 32
.Lc13_12: .double 1.0833333333333333, 1.0833333333333333
.Lc1_4:   .double 0.25, 0.25
.Lc1_6:   .double 0.16666666666666666, 0.16666666666666666
.Lc1:     .double 1.0, 1.0
.Lc3:     .double 3.0, 3.0
.Lc4:     .double 4.0, 4.0
.Lc5:     .double 5.0, 5.0
.Lc7:     .double 7.0, 7.0
.Lc11:    .double 11.0, 11.0
.Leps:    .double 1e-36, 1e-36
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ld_r1: .double 0.1
.Ld_r2: .double 0.6
.Ld_r3: .double 0.3
.Ld_l1: .double 0.3
.Ld_l2: .double 0.6
.Ld_l3: .double 0.1
