.section .rodata
.align 32
/* Vector constants (4 doubles each) */
const_13_12:    .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
const_1_4:      .double 0.25, 0.25, 0.25, 0.25
const_1_6:      .double 0.16666666666666666, 0.16666666666666666, 0.16666666666666666, 0.16666666666666666
const_eps:      .double 1e-36, 1e-36, 1e-36, 1e-36
const_d1_right: .double 0.1, 0.1, 0.1, 0.1
const_d2_right: .double 0.6, 0.6, 0.6, 0.6
const_d3_right: .double 0.3, 0.3, 0.3, 0.3
const_d1_left:  .double 0.3, 0.3, 0.3, 0.3
const_d2_left:  .double 0.6, 0.6, 0.6, 0.6
const_d3_left:  .double 0.1, 0.1, 0.1, 0.1
const_two:      .double 2.0, 2.0, 2.0, 2.0
const_three:    .double 3.0, 3.0, 3.0, 3.0
const_four:     .double 4.0, 4.0, 4.0, 4.0
const_five:     .double 5.0, 5.0, 5.0, 5.0
const_seven:    .double 7.0, 7.0, 7.0, 7.0
const_eleven:   .double 11.0, 11.0, 11.0, 11.0
const_one:      .double 1.0, 1.0, 1.0, 1.0
const_zero:     .double 0.0, 0.0, 0.0, 0.0
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
const_sign_mask:.quad 0x8000000000000000, 0x8000000000000000, 0x8000000000000000, 0x8000000000000000

/* Scalar constants */
sc_13_12:    .double 1.0833333333333333
sc_1_4:      .double 0.25
sc_1_6:      .double 0.16666666666666666
sc_eps:      .double 1e-36
sc_d1_right: .double 0.1
sc_d2_right: .double 0.6
sc_d3_right: .double 0.3
sc_d1_left:  .double 0.3
sc_d2_left:  .double 0.6
sc_d3_left:  .double 0.1
sc_two:      .double 2.0
sc_three:    .double 3.0
sc_four:     .double 4.0
sc_five:     .double 5.0
sc_seven:    .double 7.0
sc_eleven:   .double 11.0
sc_one:      .double 1.0
sc_zero:     .double 0.0
sc_abs_mask: .quad 0x7FFFFFFFFFFFFFFF
sc_sign_mask:.quad 0x8000000000000000

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Allocate stack: 10 YMM registers * 32 = 320 bytes, plus 128 bytes spill = 448 bytes */
    sub $448, %rsp

    /* Save YMM6-YMM15 (10 registers) */
    vmovupd %ymm6, (%rsp)
    vmovupd %ymm7, 32(%rsp)
    vmovupd %ymm8, 64(%rsp)
    vmovupd %ymm9, 96(%rsp)
    vmovupd %ymm10, 128(%rsp)
    vmovupd %ymm11, 160(%rsp)
    vmovupd %ymm12, 192(%rsp)
    vmovupd %ymm13, 224(%rsp)
    vmovupd %ymm14, 256(%rsp)
    vmovupd %ymm15, 288(%rsp)

    /* Arguments:
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm
       r8  = qp
    */
    /* Store smalldens, smallpres to stack for later clamping */
    movsd %xmm0, 320(%rsp)
    movsd %xmm1, 328(%rsp)

    /* Initialize loop variables */
    xor %rbx, %rbx          /* i = 0 */
    mov %rsi, %r12          /* base_q = q */
    mov %rcx, %r13          /* base_qm = qm */
    mov %r8, %r14           /* base_qp = qp */

    /* Load constant one and zero into YMM6, YMM7 */
    vbroadcastsd const_one(%rip), %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

.loop_i:
    cmp %rbx, %rdi
    jge .end_loop

    /* Load flat[i] */
    movsd (%rdx,%rbx,8), %xmm12
    vbroadcastsd %xmm12, %ymm15   /* f in ymm15 */

    /* Load s0..s4 for variables 0-3 (each cell is 56 bytes = 7*8) */
    vmovupd (%r12), %ymm0               /* cell i-2 */
    vmovupd 56(%r12), %ymm1             /* cell i-1 */
    vmovupd 112(%r12), %ymm2            /* cell i */
    vmovupd 168(%r12), %ymm3            /* cell i+1 */
    vmovupd 224(%r12), %ymm4            /* cell i+2 */

    /* ---------- Vector computation for variables 0-3 ---------- */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vmovapd %ymm1, %ymm8
    vaddpd %ymm8, %ymm8, %ymm8           /* 2*s1 */
    vsubpd %ymm8, %ymm0, %ymm8           /* s0 - 2*s1 */
    vaddpd %ymm2, %ymm8, %ymm8           /* t1 */
    vmovapd %ymm1, %ymm9
    vmulpd const_four(%rip), %ymm9, %ymm9   /* 4*s1 */
    vsubpd %ymm9, %ymm0, %ymm9           /* s0 - 4*s1 */
    vmovapd %ymm2, %ymm10
    vmulpd const_three(%rip), %ymm10, %ymm10 /* 3*s2 */
    vaddpd %ymm10, %ymm9, %ymm9          /* t2 */
    vmulpd %ymm8, %ymm8, %ymm8
    vmulpd %ymm9, %ymm9, %ymm9
    vmulpd const_13_12(%rip), %ymm8, %ymm8
    vmulpd const_1_4(%rip), %ymm9, %ymm9
    vaddpd %ymm9, %ymm8, %ymm8           /* b1 in ymm8 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vmovapd %ymm2, %ymm9
    vaddpd %ymm9, %ymm9, %ymm9           /* 2*s2 */
    vsubpd %ymm9, %ymm1, %ymm9           /* s1 - 2*s2 */
    vaddpd %ymm3, %ymm9, %ymm9           /* t1 */
    vsubpd %ymm3, %ymm1, %ymm10          /* t2 */
    vmulpd %ymm9, %ymm9, %ymm9
    vmulpd %ymm10, %ymm10, %ymm10
    vmulpd const_13_12(%rip), %ymm9, %ymm9
    vmulpd const_1_4(%rip), %ymm10, %ymm10
    vaddpd %ymm10, %ymm9, %ymm9          /* b2 in ymm9 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vmovapd %ymm3, %ymm10
    vaddpd %ymm10, %ymm10, %ymm10        /* 2*s3 */
    vsubpd %ymm10, %ymm2, %ymm10         /* s2 - 2*s3 */
    vaddpd %ymm4, %ymm10, %ymm10         /* t1 */
    vmovapd %ymm2, %ymm11
    vmulpd const_three(%rip), %ymm11, %ymm11 /* 3*s2 */
    vmovapd %ymm3, %ymm12
    vmulpd const_four(%rip), %ymm12, %ymm12  /* 4*s3 */
    vsubpd %ymm12, %ymm11, %ymm11        /* 3*s2 - 4*s3 */
    vaddpd %ymm4, %ymm11, %ymm11         /* t2 */
    vmulpd %ymm10, %ymm10, %ymm10
    vmulpd %ymm11, %ymm11, %ymm11
    vmulpd const_13_12(%rip), %ymm10, %ymm10
    vmulpd const_1_4(%rip), %ymm11, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10        /* b3 in ymm10 */

    /* tau = |b1 - b3| */
    vsubpd %ymm10, %ymm8, %ymm11
    vandpd const_abs_mask(%rip), %ymm11, %ymm11   /* tau in ymm11 */

    /* ck = 1 + tau/(bk+eps) */
    vaddpd const_eps(%rip), %ymm8, %ymm8
    vaddpd const_eps(%rip), %ymm9, %ymm9
    vaddpd const_eps(%rip), %ymm10, %ymm10
    vdivpd %ymm8, %ymm11, %ymm8
    vdivpd %ymm9, %ymm11, %ymm9
    vdivpd %ymm10, %ymm11, %ymm10
    vaddpd %ymm6, %ymm8, %ymm8     /* c1 */
    vaddpd %ymm6, %ymm9, %ymm9     /* c2 */
    vaddpd %ymm6, %ymm10, %ymm10   /* c3 */

    /* Save c1,c2,c3 for left face */
    vmovapd %ymm8, %ymm12
    vmovapd %ymm9, %ymm13
    vmovapd %ymm10, %ymm14

    /* Right face weights: d = (0.1, 0.6, 0.3) */
    vmovapd %ymm8, %ymm11
    vmulpd const_d1_right(%rip), %ymm11, %ymm11   /* a1 */
    vmovapd %ymm9, %ymm8
    vmulpd const_d2_right(%rip), %ymm8, %ymm8     /* a2 */
    vmovapd %ymm10, %ymm9
    vmulpd const_d3_right(%rip), %ymm9, %ymm9     /* a3 */
    vaddpd %ymm8, %ymm11, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10               /* sum in ymm10 */
    vdivpd %ymm10, %ymm11, %ymm11              /* w1 */
    vdivpd %ymm10, %ymm8, %ymm8                /* w2 */
    vdivpd %ymm10, %ymm9, %ymm9                /* w3 */

    /* Compute r */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 */
    vmovapd %ymm0, %ymm10
    vaddpd %ymm10, %ymm10, %ymm10        /* 2*s0 */
    vmovapd %ymm1, %ymm14
    vmulpd const_seven(%rip), %ymm14, %ymm14 /* 7*s1 */
    vsubpd %ymm14, %ymm10, %ymm10        /* 2*s0 -7*s1 */
    vmovapd %ymm2, %ymm14
    vmulpd const_eleven(%rip), %ymm14, %ymm14 /* 11*s2 */
    vaddpd %ymm14, %ymm10, %ymm10
    vmulpd const_1_6(%rip), %ymm10, %ymm10  /* term1 */

    /* term2 = (-s1 +5*s2 +2*s3)/6 */
    vxorpd const_sign_mask(%rip), %ymm1, %ymm14 /* -s1 */
    vmovapd %ymm2, %ymm15
    vmulpd const_five(%rip), %ymm15, %ymm15     /* 5*s2 */
    vaddpd %ymm15, %ymm14, %ymm14            /* -s1 +5*s2 */
    vmovapd %ymm3, %ymm15
    vaddpd %ymm15, %ymm15, %ymm15            /* 2*s3 */
    vaddpd %ymm15, %ymm14, %ymm14
    vmulpd const_1_6(%rip), %ymm14, %ymm14      /* term2 */

    /* term3 = (2*s2 +5*s3 -s4)/6 */
    vmovapd %ymm2, %ymm15
    vaddpd %ymm15, %ymm15, %ymm15            /* 2*s2 */
    vmovapd %ymm3, %ymm5
    vmulpd const_five(%rip), %ymm5, %ymm5       /* 5*s3 */
    vaddpd %ymm5, %ymm15, %ymm15
    vsubpd %ymm4, %ymm15, %ymm15
    vmulpd const_1_6(%rip), %ymm15, %ymm15      /* term3 */

    /* r = w1*term1 + w2*term2 + w3*term3 */
    vmulpd %ymm11, %ymm10, %ymm10            /* w1*term1 */
    vmulpd %ymm8, %ymm14, %ymm14             /* w2*term2 */
    vmulpd %ymm9, %ymm15, %ymm15             /* w3*term3 */
    vaddpd %ymm14, %ymm10, %ymm10
    vaddpd %ymm15, %ymm10, %ymm10            /* r in ymm10 */

    /* Save r to ymm8 */
    vmovapd %ymm10, %ymm8

    /* Restore c1,c2,c3 from ymm12,13,14 */
    vmovapd %ymm12, %ymm9
    vmovapd %ymm13, %ymm10
    vmovapd %ymm14, %ymm11

    /* Left face weights: d = (0.3, 0.6, 0.1) */
    vmulpd const_d1_left(%rip), %ymm9, %ymm9    /* a1_left */
    vmulpd const_d2_left(%rip), %ymm10, %ymm10  /* a2_left */
    vmulpd const_d3_left(%rip), %ymm11, %ymm11  /* a3_left */
    vaddpd %ymm10, %ymm9, %ymm12
    vaddpd %ymm11, %ymm12, %ymm12            /* sum in ymm12 */
    vdivpd %ymm12, %ymm9, %ymm9              /* w1_left */
    vdivpd %ymm12, %ymm10, %ymm10            /* w2_left */
    vdivpd %ymm12, %ymm11, %ymm11            /* w3_left */

    /* Compute l using accumulation */
    /* term1_left = (-s0 +5*s1 +2*s2)/6 */
    vxorpd const_sign_mask(%rip), %ymm0, %ymm12 /* -s0 */
    vmovapd %ymm1, %ymm13
    vmulpd const_five(%rip), %ymm13, %ymm13     /* 5*s1 */
    vaddpd %ymm13, %ymm12, %ymm12
    vmovapd %ymm2, %ymm13
    vaddpd %ymm13, %ymm13, %ymm13            /* 2*s2 */
    vaddpd %ymm13, %ymm12, %ymm12
    vmulpd const_1_6(%rip), %ymm12, %ymm12      /* term1_left */
    vmulpd %ymm9, %ymm12, %ymm12             /* w1_left * term1_left */
    vmovapd %ymm12, %ymm14                  /* accumulator for l */

    /* term2_left = (2*s1 +5*s2 -s3)/6 */
    vmovapd %ymm1, %ymm12
    vaddpd %ymm12, %ymm12, %ymm12            /* 2*s1 */
    vmovapd %ymm2, %ymm13
    vmulpd const_five(%rip), %ymm13, %ymm13     /* 5*s2 */
    vaddpd %ymm13, %ymm12, %ymm12
    vsubpd %ymm3, %ymm12, %ymm12
    vmulpd const_1_6(%rip), %ymm12, %ymm12      /* term2_left */
    vmulpd %ymm10, %ymm12, %ymm12            /* w2_left * term2_left */
    vaddpd %ymm12, %ymm14, %ymm14

    /* term3_left = (11*s2 -7*s3 +2*s4)/6 */
    vmovapd %ymm2, %ymm12
    vmulpd const_eleven(%rip), %ymm12, %ymm12   /* 11*s2 */
    vmovapd %ymm3, %ymm13
    vmulpd const_seven(%rip), %ymm13, %ymm13    /* 7*s3 */
    vsubpd %ymm13, %ymm12, %ymm12
    vmovapd %ymm4, %ymm13
    vaddpd %ymm13, %ymm13, %ymm13            /* 2*s4 */
    vaddpd %ymm13, %ymm12, %ymm12
    vmulpd const_1_6(%rip), %ymm12, %ymm12      /* term3_left */
    vmulpd %ymm11, %ymm12, %ymm12            /* w3_left * term3_left */
    vaddpd %ymm12, %ymm14, %ymm14            /* l in ymm14 */

    /* Flattening: reload f from xmm12 */
    vbroadcastsd %xmm12, %ymm15
    vsubpd %ymm15, %ymm6, %ymm9              /* 1-f in ymm9 */

    /* r = f*r + (1-f)*s2 */
    vmulpd %ymm15, %ymm8, %ymm8
    vmulpd %ymm9, %ymm2, %ymm10
    vaddpd %ymm10, %ymm8, %ymm8              /* r in ymm8 */

    /* l = f*l + (1-f)*s2 */
    vmulpd %ymm15, %ymm14, %ymm14
    vmulpd %ymm9, %ymm2, %ymm10
    vaddpd %ymm10, %ymm14, %ymm14            /* l in ymm14 */

    /* Monotonicity fix */
    vsubpd %ymm2, %ymm8, %ymm10              /* r - s2 */
    vsubpd %ymm14, %ymm2, %ymm11             /* s2 - l */
    vmulpd %ymm11, %ymm10, %ymm10
    vcmppd $2, %ymm7, %ymm10, %ymm10          /* mask = (r-s2)*(s2-l) <= 0 */
    vblendvpd %ymm10, %ymm2, %ymm8, %ymm8     /* r = mask ? s2 : r */
    vblendvpd %ymm10, %ymm2, %ymm14, %ymm14   /* l = mask ? s2 : l */

    /* Store variables 0-3 */
    vmovupd %ymm14, (%r13)                  /* qm[7*i+0..3] = l */
    vmovupd %ymm8, (%r14)                   /* qp[7*i+0..3] = r */

    /* ---------- Scalar part for variables 4,5,6 ---------- */
    /* Compute 1-f scalar */
    movsd sc_one(%rip), %xmm13
    subsd %xmm12, %xmm13                    /* 1-f */

    mov $4, %rcx
.loop_v:
    mov %rcx, %rax
    shl $3, %rax                            /* offset = v*8 */

    /* Load s0..s4 */
    movsd (%r12,%rax), %xmm0
    movsd 56(%r12,%rax), %xmm1
    movsd 112(%r12,%rax), %xmm2
    movsd 168(%r12,%rax), %xmm3
    movsd 224(%r12,%rax), %xmm4

    /* b1 */
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6                      /* t1 */
    movsd %xmm1, %xmm5
    mulsd sc_four(%rip), %xmm5
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd sc_three(%rip), %xmm5
    addsd %xmm5, %xmm7                      /* t2 */
    mulsd %xmm6, %xmm6
    mulsd %xmm7, %xmm7
    mulsd sc_13_12(%rip), %xmm6
    mulsd sc_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6                      /* b1 in xmm6 */

    /* b2 */
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm1, %xmm7
    subsd %xmm5, %xmm7
    addsd %xmm3, %xmm7                      /* t1 */
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5                      /* t2 */
    mulsd %xmm7, %xmm7
    mulsd %xmm5, %xmm5
    mulsd sc_13_12(%rip), %xmm7
    mulsd sc_1_4(%rip), %xmm5
    addsd %xmm5, %xmm7                      /* b2 in xmm7 */

    /* b3 */
    movsd %xmm3, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm2, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm4, %xmm8                      /* t1 */
    movsd %xmm2, %xmm5
    mulsd sc_three(%rip), %xmm5
    movsd %xmm3, %xmm9
    mulsd sc_four(%rip), %xmm9
    subsd %xmm9, %xmm5
    addsd %xmm4, %xmm5                      /* t2 */
    mulsd %xmm8, %xmm8
    mulsd %xmm5, %xmm5
    mulsd sc_13_12(%rip), %xmm8
    mulsd sc_1_4(%rip), %xmm5
    addsd %xmm5, %xmm8                      /* b3 in xmm8 */

    /* tau = |b1 - b3| */
    movsd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    movapd sc_abs_mask(%rip), %xmm10
    andpd %xmm10, %xmm9                     /* tau */

    /* ck = 1 + tau/(bk+eps) */
    addsd sc_eps(%rip), %xmm6
    addsd sc_eps(%rip), %xmm7
    addsd sc_eps(%rip), %xmm8
    movsd %xmm9, %xmm10
    divsd %xmm6, %xmm10
    addsd sc_one(%rip), %xmm10                 /* c1 */
    movsd %xmm9, %xmm11
    divsd %xmm7, %xmm11
    addsd sc_one(%rip), %xmm11                 /* c2 */
    movsd %xmm9, %xmm14
    divsd %xmm8, %xmm14
    addsd sc_one(%rip), %xmm14                 /* c3 */

    /* Save c1,c2,c3 to stack */
    movsd %xmm10, 336(%rsp)
    movsd %xmm11, 344(%rsp)
    movsd %xmm14, 352(%rsp)

    /* Right face weights */
    movsd %xmm10, %xmm5
    mulsd sc_d1_right(%rip), %xmm5             /* a1 */
    movsd %xmm11, %xmm6
    mulsd sc_d2_right(%rip), %xmm6             /* a2 */
    movsd %xmm14, %xmm7
    mulsd sc_d3_right(%rip), %xmm7             /* a3 */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8                     /* sum */
    divsd %xmm8, %xmm5                      /* w1 */
    divsd %xmm8, %xmm6                      /* w2 */
    divsd %xmm8, %xmm7                      /* w3 */

    /* Compute r */
    /* term1 */
    movsd %xmm0, %xmm8
    addsd %xmm8, %xmm8
    movsd %xmm1, %xmm9
    mulsd sc_seven(%rip), %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    mulsd sc_eleven(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd sc_1_6(%rip), %xmm8                  /* term1 */
    mulsd %xmm5, %xmm8                      /* w1*term1 */

    /* term2 */
    movsd %xmm1, %xmm9
    movapd sc_sign_mask(%rip), %xmm10
    xorpd %xmm10, %xmm9            /* -s1 */
    movsd %xmm2, %xmm10
    mulsd sc_five(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    mulsd sc_1_6(%rip), %xmm9                  /* term2 */
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8

    /* term3 */
    movsd %xmm2, %xmm9
    addsd %xmm9, %xmm9
    movsd %xmm3, %xmm10
    mulsd sc_five(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm4, %xmm9
    mulsd sc_1_6(%rip), %xmm9                  /* term3 */
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8                      /* r in xmm8 */

    /* Left face weights: restore c1,c2,c3 */
    movsd 336(%rsp), %xmm10
    movsd 344(%rsp), %xmm11
    movsd 352(%rsp), %xmm14
    movsd %xmm10, %xmm5
    mulsd sc_d1_left(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd sc_d2_left(%rip), %xmm6
    movsd %xmm14, %xmm7
    mulsd sc_d3_left(%rip), %xmm7
    movsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm7, %xmm9                     /* sum */
    divsd %xmm9, %xmm5                      /* w1_left */
    divsd %xmm9, %xmm6                      /* w2_left */
    divsd %xmm9, %xmm7                      /* w3_left */

    /* Compute l */
    /* term1_left */
    movsd %xmm0, %xmm9
    movapd sc_sign_mask(%rip), %xmm10
    xorpd %xmm10, %xmm9            /* -s0 */
    movsd %xmm1, %xmm10
    mulsd sc_five(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    mulsd sc_1_6(%rip), %xmm9                  /* term1_left */
    mulsd %xmm5, %xmm9                      /* w1_left*term1_left */

    /* term2_left */
    movsd %xmm1, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm2, %xmm11
    mulsd sc_five(%rip), %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm3, %xmm10
    mulsd sc_1_6(%rip), %xmm10                 /* term2_left */
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9

    /* term3_left */
    movsd %xmm2, %xmm10
    mulsd sc_eleven(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd sc_seven(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd sc_1_6(%rip), %xmm10                 /* term3_left */
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm9                     /* l in xmm9 */

    /* Flattening */
    mulsd %xmm12, %xmm8                     /* f*r */
    movsd %xmm2, %xmm10
    mulsd %xmm13, %xmm10                    /* (1-f)*s2 */
    addsd %xmm10, %xmm8                     /* r */

    mulsd %xmm12, %xmm9                     /* f*l */
    movsd %xmm2, %xmm10
    mulsd %xmm13, %xmm10                    /* (1-f)*s2 */
    addsd %xmm10, %xmm9                     /* l */

    /* Monotonicity fix */
    movsd %xmm8, %xmm10
    subsd %xmm2, %xmm10                     /* r - s2 */
    movsd %xmm2, %xmm11
    subsd %xmm9, %xmm11                     /* s2 - l */
    mulsd %xmm11, %xmm10
    ucomisd sc_zero(%rip), %xmm10
    jbe .mono_fix
    jmp .store_scalar
.mono_fix:
    movsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
.store_scalar:
    movsd %xmm9, (%r13,%rax)               /* qm */
    movsd %xmm8, (%r14,%rax)               /* qp */

    inc %rcx
    cmp $7, %rcx
    jl .loop_v

    /* ---------- Clamping density (var0) and pressure (var4) ---------- */
    /* Load smalldens, smallpres from stack */
    movsd 320(%rsp), %xmm10
    movsd 328(%rsp), %xmm11

    /* qm density */
    movsd (%r13), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, (%r13)
    /* qp density */
    movsd (%r14), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, (%r14)
    /* qm pressure */
    movsd 32(%r13), %xmm0
    maxsd %xmm11, %xmm0
    movsd %xmm0, 32(%r13)
    /* qp pressure */
    movsd 32(%r14), %xmm0
    maxsd %xmm11, %xmm0
    movsd %xmm0, 32(%r14)

    /* Next cell */
    inc %rbx
    add $56, %r12
    add $56, %r13
    add $56, %r14
    jmp .loop_i

.end_loop:
    /* Restore YMM6-YMM15 */
    vmovupd (%rsp), %ymm6
    vmovupd 32(%rsp), %ymm7
    vmovupd 64(%rsp), %ymm8
    vmovupd 96(%rsp), %ymm9
    vmovupd 128(%rsp), %ymm10
    vmovupd 160(%rsp), %ymm11
    vmovupd 192(%rsp), %ymm12
    vmovupd 224(%rsp), %ymm13
    vmovupd 256(%rsp), %ymm14
    vmovupd 288(%rsp), %ymm15
    add $448, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spark_weno, .-spark_weno
