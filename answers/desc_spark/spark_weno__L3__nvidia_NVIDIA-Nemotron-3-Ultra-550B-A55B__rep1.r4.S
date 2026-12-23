.section .rodata
.align 32
c_13_12:
    .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
c_1_4:
    .double 0.25, 0.25, 0.25, 0.25
c_1_6:
    .double 0.16666666666666666, 0.16666666666666666, 0.16666666666666666, 0.16666666666666666
c_0_1:
    .double 0.1, 0.1, 0.1, 0.1
c_0_6:
    .double 0.6, 0.6, 0.6, 0.6
c_0_3:
    .double 0.3, 0.3, 0.3, 0.3
c_eps:
    .double 1e-36, 1e-36, 1e-36, 1e-36
c_1:
    .double 1.0, 1.0, 1.0, 1.0
c_2:
    .double 2.0, 2.0, 2.0, 2.0
c_3:
    .double 3.0, 3.0, 3.0, 3.0
c_4:
    .double 4.0, 4.0, 4.0, 4.0
c_5:
    .double 5.0, 5.0, 5.0, 5.0
c_7:
    .double 7.0, 7.0, 7.0, 7.0
c_11:
    .double 11.0, 11.0, 11.0, 11.0
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.align 16
.globl spark_weno
.type spark_weno, @function
spark_weno:
    pushq   %rbx
    subq    $160, %rsp               /* 160 bytes stack, 16-byte aligned after push */

    /* Save arguments */
    movq    %rdi, %rbx               /* n */
    movq    %rsi, %r10               /* q base (will become q_s0_ptr) */
    movq    %rdx, %r11               /* flat base */
    movq    %rcx, %r12               /* qm base */
    movq    %r8,  %r13               /* qp base */

    /* Save smalldens, smallpres to stack */
    movsd   %xmm0, (%rsp)            /* smalldens at offset 0 */
    movsd   %xmm1, 8(%rsp)           /* smallpres at offset 8 */

    /* Initialize constant vectors */
    vbroadcastsd c_1(%rip), %ymm14   /* one_vec */
    vxorpd  %ymm15, %ymm15, %ymm15   /* zero_vec */

    testq   %rbx, %rbx
    jz      .Lend

.Lloop_cell:
    /* Load flat[i] */
    vmovsd  (%r11), %xmm0
    vbroadcastsd %xmm0, %ymm12       /* flat_vec */
    vsubpd  %ymm12, %ymm14, %ymm13   /* one_minus_flat = 1 - flat_vec */

    /* Save flat_vec and one_minus_flat for later mixing (unaligned) */
    vmovupd %ymm12, 96(%rsp)
    vmovupd %ymm13, 128(%rsp)

    /* Save scalar flat_i for scalar chunk */
    movsd   %xmm0, 56(%rsp)

    /* Load s0..s4 for variables 0..3 (AVX2 chunk) */
    vmovupd (%r10), %ymm0            /* s0 */
    vmovupd 56(%r10), %ymm1          /* s1 */
    vmovupd 112(%r10), %ymm2         /* s2 */
    vmovupd 168(%r10), %ymm3         /* s3 */
    vmovupd 224(%r10), %ymm4         /* s4 */

    /* --- Compute b1 --- */
    vmovapd %ymm1, %ymm5
    vaddpd  %ymm5, %ymm5, %ymm5      /* 2*s1 */
    vsubpd  %ymm5, %ymm0, %ymm5      /* s0 - 2*s1 */
    vaddpd  %ymm5, %ymm5, %ymm2      /* + s2 -> tmp1 in ymm5 */
    vmulpd  %ymm5, %ymm5, %ymm5      /* tmp1^2 */
    vmulpd  %ymm5, c_13_12(%rip), %ymm5  /* 13/12 * tmp1^2 */

    vmovapd %ymm1, %ymm6
    vaddpd  %ymm6, %ymm6, %ymm6      /* 2*s1 */
    vaddpd  %ymm6, %ymm6, %ymm6      /* 4*s1 */
    vsubpd  %ymm6, %ymm0, %ymm6      /* s0 - 4*s1 */
    vmovapd %ymm2, %ymm7
    vaddpd  %ymm7, %ymm7, %ymm7      /* 2*s2 */
    vaddpd  %ymm7, %ymm7, %ymm2      /* 3*s2 */
    vaddpd  %ymm6, %ymm6, %ymm7      /* s0 - 4*s1 + 3*s2 -> tmp2 in ymm6 */
    vmulpd  %ymm6, %ymm6, %ymm6      /* tmp2^2 */
    vmulpd  %ymm6, c_1_4(%rip), %ymm6    /* 1/4 * tmp2^2 */

    vaddpd  %ymm6, %ymm5, %ymm5      /* b1 in ymm5 */

    /* --- Compute b2 --- */
    vmovapd %ymm2, %ymm6
    vaddpd  %ymm6, %ymm6, %ymm6      /* 2*s2 */
    vsubpd  %ymm6, %ymm1, %ymm6      /* s1 - 2*s2 */
    vaddpd  %ymm6, %ymm6, %ymm3      /* + s3 -> tmp3 in ymm6 */
    vmulpd  %ymm6, %ymm6, %ymm6      /* tmp3^2 */
    vmulpd  %ymm6, c_13_12(%rip), %ymm6  /* 13/12 * tmp3^2 */

    vsubpd  %ymm3, %ymm1, %ymm7      /* s1 - s3 -> tmp4 in ymm7 */
    vmulpd  %ymm7, %ymm7, %ymm7      /* tmp4^2 */
    vmulpd  %ymm7, c_1_4(%rip), %ymm7    /* 1/4 * tmp4^2 */

    vaddpd  %ymm7, %ymm6, %ymm6      /* b2 in ymm6 */

    /* --- Compute b3 --- */
    vmovapd %ymm3, %ymm7
    vaddpd  %ymm7, %ymm7, %ymm7      /* 2*s3 */
    vsubpd  %ymm7, %ymm2, %ymm7      /* s2 - 2*s3 */
    vaddpd  %ymm7, %ymm7, %ymm4      /* + s4 -> tmp5 in ymm7 */
    vmulpd  %ymm7, %ymm7, %ymm7      /* tmp5^2 */
    vmulpd  %ymm7, c_13_12(%rip), %ymm7  /* 13/12 * tmp5^2 */

    vmovapd %ymm2, %ymm8
    vaddpd  %ymm8, %ymm8, %ymm8      /* 2*s2 */
    vaddpd  %ymm8, %ymm8, %ymm2      /* 3*s2 */
    vmovapd %ymm3, %ymm9
    vaddpd  %ymm9, %ymm9, %ymm9      /* 2*s3 */
    vaddpd  %ymm9, %ymm9, %ymm9      /* 4*s3 */
    vsubpd  %ymm9, %ymm8, %ymm8      /* 3*s2 - 4*s3 */
    vaddpd  %ymm8, %ymm8, %ymm4      /* + s4 -> tmp6 in ymm8 */
    vmulpd  %ymm8, %ymm8, %ymm8      /* tmp6^2 */
    vmulpd  %ymm8, c_1_4(%rip), %ymm8    /* 1/4 * tmp6^2 */

    vaddpd  %ymm8, %ymm7, %ymm7      /* b3 in ymm7 */

    /* --- tau = |b1 - b3| --- */
    vsubpd  %ymm7, %ymm5, %ymm8      /* b1 - b3 */
    vandpd  abs_mask(%rip), %ymm8, %ymm8   /* tau in ymm8 */

    /* --- c1 = 1 + tau/(b1+eps) --- */
    vaddpd  c_eps(%rip), %ymm5, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  c_1(%rip), %ymm9, %ymm9      /* c1 in ymm9 */

    /* --- c2 = 1 + tau/(b2+eps) --- */
    vaddpd  c_eps(%rip), %ymm6, %ymm10
    vdivpd  %ymm10, %ymm8, %ymm10
    vaddpd  c_1(%rip), %ymm10, %ymm10    /* c2 in ymm10 */

    /* --- c3 = 1 + tau/(b3+eps) --- */
    vaddpd  c_eps(%rip), %ymm7, %ymm11
    vdivpd  %ymm11, %ymm8, %ymm11
    vaddpd  c_1(%rip), %ymm11, %ymm11    /* c3 in ymm11 */

    /* Save c1,c2,c3 for left face */
    vmovapd %ymm9, %ymm5
    vmovapd %ymm10, %ymm6
    vmovapd %ymm11, %ymm7

    /* --- Right face candidates --- */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmovapd %ymm0, %ymm12
    vaddpd  %ymm12, %ymm12, %ymm12     /* 2*s0 */
    vmovapd %ymm1, %ymm13
    vmulpd  %ymm13, c_7(%rip), %ymm13  /* 7*s1 */
    vsubpd  %ymm13, %ymm12, %ymm12     /* 2*s0 - 7*s1 */
    vmovapd %ymm2, %ymm13
    vmulpd  %ymm13, c_11(%rip), %ymm13 /* 11*s2 */
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  %ymm12, c_1_6(%rip), %ymm12    /* r1 in ymm12 */

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    vsubpd  %ymm1, %ymm15, %ymm13      /* -s1 */
    vmovapd %ymm2, %ymm14
    vmulpd  %ymm14, c_5(%rip), %ymm14  /* 5*s2 */
    vaddpd  %ymm14, %ymm13, %ymm13     /* -s1 + 5*s2 */
    vmovapd %ymm3, %ymm14
    vaddpd  %ymm14, %ymm14, %ymm14     /* 2*s3 */
    vaddpd  %ymm14, %ymm13, %ymm13     /* -s1 + 5*s2 + 2*s3 */
    vmulpd  %ymm13, c_1_6(%rip), %ymm13    /* r2 in ymm13 */

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    vmovapd %ymm2, %ymm14
    vaddpd  %ymm14, %ymm14, %ymm14     /* 2*s2 */
    vmovapd %ymm3, %ymm8
    vmulpd  %ymm8, c_5(%rip), %ymm8    /* 5*s3 */
    vaddpd  %ymm8, %ymm14, %ymm14      /* 2*s2 + 5*s3 */
    vsubpd  %ymm4, %ymm14, %ymm14      /* - s4 */
    vmulpd  %ymm14, c_1_6(%rip), %ymm14    /* r3 in ymm14 */

    /* --- Right face weights --- */
    vmulpd  %ymm5, c_0_1(%rip), %ymm8      /* w1r in ymm8 */
    vmulpd  %ymm6, c_0_6(%rip), %ymm9      /* w2r in ymm9 */
    vmulpd  %ymm7, c_0_3(%rip), %ymm10     /* w3r in ymm10 */
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11         /* sum_wr in ymm11 */
    vmulpd  %ymm12, %ymm8, %ymm8
    vmulpd  %ymm13, %ymm9, %ymm9
    vmulpd  %ymm14, %ymm10, %ymm10
    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8
    vdivpd  %ymm11, %ymm8, %ymm8           /* qp_val in ymm8 */

    /* --- Left face candidates --- */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    vsubpd  %ymm0, %ymm15, %ymm12      /* -s0 */
    vmovapd %ymm1, %ymm13
    vmulpd  %ymm13, c_5(%rip), %ymm13  /* 5*s1 */
    vaddpd  %ymm13, %ymm12, %ymm12     /* -s0 + 5*s1 */
    vmovapd %ymm2, %ymm13
    vaddpd  %ymm13, %ymm13, %ymm13     /* 2*s2 */
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  %ymm12, c_1_6(%rip), %ymm12    /* l1 in ymm12 */

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    vmovapd %ymm1, %ymm13
    vaddpd  %ymm13, %ymm13, %ymm13     /* 2*s1 */
    vmovapd %ymm2, %ymm14
    vmulpd  %ymm14, c_5(%rip), %ymm14  /* 5*s2 */
    vaddpd  %ymm14, %ymm13, %ymm13     /* 2*s1 + 5*s2 */
    vsubpd  %ymm3, %ymm13, %ymm13      /* - s3 */
    vmulpd  %ymm13, c_1_6(%rip), %ymm13    /* l2 in ymm13 */

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmovapd %ymm2, %ymm14
    vmulpd  %ymm14, c_11(%rip), %ymm14 /* 11*s2 */
    vmovapd %ymm3, %ymm8
    vmulpd  %ymm8, c_7(%rip), %ymm8    /* 7*s3 */
    vsubpd  %ymm8, %ymm14, %ymm14      /* 11*s2 - 7*s3 */
    vmovapd %ymm4, %ymm8
    vaddpd  %ymm8, %ymm8, %ymm8        /* 2*s4 */
    vaddpd  %ymm8, %ymm14, %ymm14      /* 11*s2 - 7*s3 + 2*s4 */
    vmulpd  %ymm14, c_1_6(%rip), %ymm14    /* l3 in ymm14 */

    /* --- Left face weights --- */
    vmulpd  %ymm5, c_0_3(%rip), %ymm9      /* w1l in ymm9 */
    vmulpd  %ymm6, c_0_6(%rip), %ymm10     /* w2l in ymm10 */
    vmulpd  %ymm7, c_0_1(%rip), %ymm11     /* w3l in ymm11 */
    vaddpd  %ymm10, %ymm9, %ymm8
    vaddpd  %ymm11, %ymm8, %ymm8           /* sum_wl in ymm8 */
    vmulpd  %ymm12, %ymm9, %ymm9
    vmulpd  %ymm13, %ymm10, %ymm10
    vmulpd  %ymm14, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm11, %ymm9, %ymm9
    vdivpd  %ymm8, %ymm9, %ymm9            /* qm_val in ymm9 */

    /* Restore flat_vec and one_minus_flat for mixing */
    vmovupd 96(%rsp), %ymm12
    vmovupd 128(%rsp), %ymm13

    /* --- Mix with flat --- */
    vmulpd  %ymm12, %ymm8, %ymm8           /* flat * qp_val */
    vmulpd  %ymm2, %ymm13, %ymm10          /* (1-flat) * s2 */
    vaddpd  %ymm10, %ymm8, %ymm8           /* qp_val mixed */

    vmulpd  %ymm12, %ymm9, %ymm9
    vmulpd  %ymm2, %ymm13, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9           /* qm_val mixed */

    /* --- Condition: (qp_val - s2) * (s2 - qm_val) <= 0 --- */
    vsubpd  %ymm2, %ymm8, %ymm10           /* qp_val - s2 */
    vsubpd  %ymm9, %ymm2, %ymm11           /* s2 - qm_val */
    vmulpd  %ymm11, %ymm10, %ymm10         /* product */
    vcmplepd %ymm15, %ymm10, %ymm10        /* mask (product <= 0) in ymm10 */
    vandpd  %ymm2, %ymm10, %ymm11          /* mask & s2 */
    vandnpd %ymm10, %ymm8, %ymm12          /* ~mask & qp_val */
    vorpd   %ymm12, %ymm11, %ymm8          /* final qp_val */
    vandpd  %ymm2, %ymm10, %ymm11          /* mask & s2 */
    vandnpd %ymm10, %ymm9, %ymm12          /* ~mask & qm_val */
    vorpd   %ymm12, %ymm11, %ymm9          /* final qm_val */

    /* Store qp and qm for variables 0..3 */
    vmovupd %ymm8, (%r13)
    vmovupd %ymm9, (%r12)

    /* ============================================================
       Scalar chunk for variables 4,5,6
       ============================================================ */
    /* Prepare scalar constants */
    movsd   56(%rsp), %xmm2          /* flat_i (saved earlier) */
    movsd   c_1(%rip), %xmm3
    subsd   %xmm2, %xmm3             /* xmm3 = 1 - flat_i */
    xorpd   %xmm1, %xmm1             /* zero scalar */

    /* We'll process v=4,5,6 with offsets 32, 40, 48. */
    movq    $32, %r9                 /* offset */
.Lscalar_loop:
    /* Load s0..s4 for this variable */
    movsd   (%r10,%r9), %xmm5        /* s0 */
    movsd   56(%r10,%r9), %xmm6      /* s1 */
    movsd   112(%r10,%r9), %xmm7     /* s2 */
    movsd   168(%r10,%r9), %xmm8     /* s3 */
    movsd   224(%r10,%r9), %xmm9     /* s4 */

    /* --- Compute b1 --- */
    movsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm5, %xmm10
    addsd   %xmm7, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   c_13_12(%rip), %xmm10    /* part1 in xmm10 */

    movsd   %xmm6, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm11
    subsd   %xmm11, %xmm5, %xmm11
    movsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   c_1_4(%rip), %xmm11      /* part2 in xmm11 */

    addsd   %xmm11, %xmm10           /* b1 in xmm10 */

    /* --- Compute b2 --- */
    movsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm11
    subsd   %xmm11, %xmm6, %xmm11
    addsd   %xmm8, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   c_13_12(%rip), %xmm11    /* part1_b2 in xmm11 */

    subsd   %xmm8, %xmm6, %xmm12     /* tmp4 */
    mulsd   %xmm12, %xmm12
    mulsd   c_1_4(%rip), %xmm12      /* part2_b2 in xmm12 */

    addsd   %xmm12, %xmm11           /* b2 in xmm11 */

    /* --- Compute b3 --- */
    movsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm12
    subsd   %xmm12, %xmm7, %xmm12
    addsd   %xmm9, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   c_13_12(%rip), %xmm12    /* part1_b3 in xmm12 */

    movsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm7, %xmm13
    movsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm9, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   c_1_4(%rip), %xmm13      /* part2_b3 in xmm13 */

    addsd   %xmm13, %xmm12           /* b3 in xmm12 */

    /* --- tau = |b1 - b3| --- */
    subsd   %xmm12, %xmm10, %xmm13
    andpd   abs_mask(%rip), %xmm13   /* tau in xmm13 */

    /* --- c1 = 1 + tau/(b1+eps) --- */
    addsd   c_eps(%rip), %xmm10, %xmm14
    divsd   %xmm14, %xmm13
    addsd   c_1(%rip), %xmm13        /* c1 in xmm13 */
    movsd   %xmm13, 16(%rsp)         /* save c1 to stack */

    /* --- c2 = 1 + tau/(b2+eps) --- */
    addsd   c_eps(%rip), %xmm11, %xmm14
    divsd   %xmm14, %xmm13
    addsd   c_1(%rip), %xmm13        /* c2 in xmm13 */
    movsd   %xmm13, 24(%rsp)         /* save c2 to stack */

    /* --- c3 = 1 + tau/(b3+eps) --- */
    addsd   c_eps(%rip), %xmm12, %xmm14
    divsd   %xmm14, %xmm13
    addsd   c_1(%rip), %xmm13        /* c3 in xmm13 */
    movsd   %xmm13, 32(%rsp)         /* save c3 to stack */

    /* Reload c1, c2, c3 for right face weights */
    movsd   16(%rsp), %xmm13         /* c1 */
    movsd   24(%rsp), %xmm14         /* c2 */
    movsd   32(%rsp), %xmm15         /* c3 */

    /* --- Right face candidates --- */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm6, %xmm11
    mulsd   c_7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm7, %xmm11
    mulsd   c_11(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   c_1_6(%rip), %xmm10      /* r1 in xmm10 */

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    subsd   %xmm6, %xmm1, %xmm11     /* -s1 */
    movsd   %xmm7, %xmm12
    mulsd   c_5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   c_1_6(%rip), %xmm11      /* r2 in xmm11 */

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm12
    movsd   %xmm8, %xmm13
    mulsd   c_5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm9, %xmm12
    mulsd   c_1_6(%rip), %xmm12      /* r3 in xmm12 */

    /* --- Right face weights --- */
    /* w1r = 0.1 * c1 */
    mulsd   c_0_1(%rip), %xmm13      /* w1r in xmm13 */
    /* w2r = 0.6 * c2 */
    mulsd   c_0_6(%rip), %xmm14      /* w2r in xmm14 */
    /* w3r = 0.3 * c3 */
    mulsd   c_0_3(%rip), %xmm15      /* w3r in xmm15 */

    /* sum_wr = w1r + w2r + w3r */
    movsd   %xmm13, %xmm4            /* sum_wr in xmm4 */
    addsd   %xmm14, %xmm4
    addsd   %xmm15, %xmm4

    /* qp_val = (w1r*r1 + w2r*r2 + w3r*r3) / sum_wr */
    mulsd   %xmm10, %xmm13           /* w1r * r1 */
    mulsd   %xmm11, %xmm14           /* w2r * r2 */
    mulsd   %xmm12, %xmm15           /* w3r * r3 */
    addsd   %xmm14, %xmm13
    addsd   %xmm15, %xmm13           /* numerator in xmm13 */
    divsd   %xmm4, %xmm13            /* qp_val in xmm13 */
    movsd   %xmm13, 40(%rsp)         /* save qp_val to stack */

    /* --- Left face candidates --- */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    subsd   %xmm5, %xmm1, %xmm10     /* -s0 */
    movsd   %xmm6, %xmm11
    mulsd   c_5(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   c_1_6(%rip), %xmm10      /* l1 in xmm10 */

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm6, %xmm11
    addsd   %xmm11, %xmm11
    movsd   %xmm7, %xmm12
    mulsd   c_5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm8, %xmm11
    mulsd   c_1_6(%rip), %xmm11      /* l2 in xmm11 */

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm7, %xmm12
    mulsd   c_11(%rip), %xmm12
    movsd   %xmm8, %xmm13
    mulsd   c_7(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   c_1_6(%rip), %xmm12      /* l3 in xmm12 */

    /* --- Left face weights --- */
    /* Reload c1,c2,c3 from stack */
    movsd   16(%rsp), %xmm13         /* c1 */
    movsd   24(%rsp), %xmm14         /* c2 */
    movsd   32(%rsp), %xmm15         /* c3 */

    /* w1l = 0.3 * c1 */
    mulsd   c_0_3(%rip), %xmm13      /* w1l */
    /* w2l = 0.6 * c2 */
    mulsd   c_0_6(%rip), %xmm14      /* w2l */
    /* w3l = 0.1 * c3 */
    mulsd   c_0_1(%rip), %xmm15      /* w3l */

    /* sum_wl = w1l + w2l + w3l */
    movsd   %xmm13, %xmm4            /* sum_wl in xmm4 */
    addsd   %xmm14, %xmm4
    addsd   %xmm15, %xmm4

    /* qm_val = (w1l*l1 + w2l*l2 + w3l*l3) / sum_wl */
    mulsd   %xmm10, %xmm13           /* w1l * l1 */
    mulsd   %xmm11, %xmm14           /* w2l * l2 */
    mulsd   %xmm12, %xmm15           /* w3l * l3 */
    addsd   %xmm14, %xmm13
    addsd   %xmm15, %xmm13           /* numerator in xmm13 */
    divsd   %xmm4, %xmm13            /* qm_val in xmm13 */
    movsd   %xmm13, 48(%rsp)         /* save qm_val to stack */

    /* Reload qp_val and qm_val */
    movsd   40(%rsp), %xmm13         /* qp_val */
    movsd   48(%rsp), %xmm14         /* qm_val */

    /* --- Mix with flat --- */
    /* qp_val = flat * qp_val + (1-flat) * s2 */
    mulsd   %xmm2, %xmm13
    movsd   %xmm7, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm13           /* qp_val mixed in xmm13 */

    /* qm_val = flat * qm_val + (1-flat) * s2 */
    mulsd   %xmm2, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14           /* qm_val mixed in xmm14 */

    /* --- Condition: (qp_val - s2) * (s2 - qm_val) <= 0 --- */
    movsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13, %xmm15   /* qp_val - s2 */
    subsd   %xmm14, %xmm7, %xmm7     /* s2 - qm_val */
    mulsd   %xmm7, %xmm15
    ucomisd %xmm1, %xmm15            /* compare product with 0 */
    jbe     .Lscalar_condition_true  /* if product <= 0 */
    /* else keep computed values */
    jmp     .Lscalar_store
.Lscalar_condition_true:
    movsd   112(%r10,%r9), %xmm13    /* reload s2 */
    movsd   %xmm13, %xmm14           /* qp_val = s2, qm_val = s2 */
.Lscalar_store:
    /* Store qp_val and qm_val */
    movsd   %xmm13, (%r13,%r9)
    movsd   %xmm14, (%r12,%r9)

    /* Next variable */
    addq    $8, %r9
    cmpq    $56, %r9
    jl      .Lscalar_loop

    /* ============================================================
       Apply density and pressure floors
       ============================================================ */
    /* Density is variable 0 (offset 0), Pressure is variable 4 (offset 32) */
    /* qm density floor */
    movsd   (%r12), %xmm0
    movsd   (%rsp), %xmm1            /* smalldens */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12)
    /* qp density floor */
    movsd   (%r13), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13)
    /* qm pressure floor */
    movsd   32(%r12), %xmm0
    movsd   8(%rsp), %xmm1           /* smallpres */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r12)
    /* qp pressure floor */
    movsd   32(%r13), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r13)

    /* Next cell */
    addq    $56, %r10
    addq    $8, %r11
    addq    $56, %r12
    addq    $56, %r13
    decq    %rbx
    jnz     .Lloop_cell

.Lend:
    addq    $160, %rsp
    popq    %rbx
    ret
