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
    push rbx
    push r12
    push r13
    push r14
    push r15

    /* Allocate stack: 320 bytes for YMM6-15, 64 bytes for spill */
    sub rsp, 384

    /* Save YMM6-YMM15 */
    vmovupd [rsp], ymm6
    vmovupd [rsp+32], ymm7
    vmovupd [rsp+64], ymm8
    vmovupd [rsp+96], ymm9
    vmovupd [rsp+128], ymm10
    vmovupd [rsp+160], ymm11
    vmovupd [rsp+192], ymm12
    vmovupd [rsp+224], ymm13
    vmovupd [rsp+256], ymm14
    vmovupd [rsp+288], ymm15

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
    movsd [rsp+320], xmm0
    movsd [rsp+328], xmm1

    /* Initialize loop variables */
    xor rbx, rbx          /* i = 0 */
    mov r12, rsi          /* base_q = q */
    mov r13, rcx          /* base_qm = qm */
    mov r14, r8           /* base_qp = qp */

    /* Load constant one and zero into YMM6, YMM7 */
    vbroadcastsd ymm6, [const_one]
    vxorpd ymm7, ymm7, ymm7

.loop_i:
    cmp rbx, rdi
    jge .end_loop

    /* Load flat[i] */
    movsd xmm12, [rdx + rbx*8]
    vbroadcastsd ymm15, xmm12   /* f in ymm15 */

    /* Load s0..s4 for variables 0-3 */
    vmovupd ymm0, [r12]               /* cell i-2 */
    vmovupd ymm1, [r12+56]            /* cell i-1 */
    vmovupd ymm2, [r12+112]           /* cell i */
    vmovupd ymm3, [r12+168]           /* cell i+1 */
    vmovupd ymm4, [r12+224]           /* cell i+2 */

    /* ---------- Vector computation for variables 0-3 ---------- */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vmovapd ymm8, ymm1
    vaddpd ymm8, ymm8, ymm8           /* 2*s1 */
    vsubpd ymm8, ymm0, ymm8           /* s0 - 2*s1 */
    vaddpd ymm8, ymm8, ymm2           /* t1 */
    vmovapd ymm9, ymm1
    vmulpd ymm9, ymm9, [const_four]   /* 4*s1 */
    vsubpd ymm9, ymm0, ymm9           /* s0 - 4*s1 */
    vmovapd ymm10, ymm2
    vmulpd ymm10, ymm10, [const_three] /* 3*s2 */
    vaddpd ymm9, ymm9, ymm10          /* t2 */
    vmulpd ymm8, ymm8, ymm8
    vmulpd ymm9, ymm9, ymm9
    vmulpd ymm8, ymm8, [const_13_12]
    vmulpd ymm9, ymm9, [const_1_4]
    vaddpd ymm8, ymm8, ymm9           /* b1 in ymm8 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vmovapd ymm9, ymm2
    vaddpd ymm9, ymm9, ymm9           /* 2*s2 */
    vsubpd ymm9, ymm1, ymm9           /* s1 - 2*s2 */
    vaddpd ymm9, ymm9, ymm3           /* t1 */
    vsubpd ymm10, ymm1, ymm3          /* t2 */
    vmulpd ymm9, ymm9, ymm9
    vmulpd ymm10, ymm10, ymm10
    vmulpd ymm9, ymm9, [const_13_12]
    vmulpd ymm10, ymm10, [const_1_4]
    vaddpd ymm9, ymm9, ymm10          /* b2 in ymm9 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vmovapd ymm10, ymm3
    vaddpd ymm10, ymm10, ymm10        /* 2*s3 */
    vsubpd ymm10, ymm2, ymm10         /* s2 - 2*s3 */
    vaddpd ymm10, ymm10, ymm4         /* t1 */
    vmovapd ymm11, ymm2
    vmulpd ymm11, ymm11, [const_three] /* 3*s2 */
    vmovapd ymm12, ymm3
    vmulpd ymm12, ymm12, [const_four]  /* 4*s3 */
    vsubpd ymm11, ymm11, ymm12        /* 3*s2 - 4*s3 */
    vaddpd ymm11, ymm11, ymm4         /* t2 */
    vmulpd ymm10, ymm10, ymm10
    vmulpd ymm11, ymm11, ymm11
    vmulpd ymm10, ymm10, [const_13_12]
    vmulpd ymm11, ymm11, [const_1_4]
    vaddpd ymm10, ymm10, ymm11        /* b3 in ymm10 */

    /* tau = |b1 - b3| */
    vsubpd ymm11, ymm8, ymm10
    vandpd ymm11, ymm11, [const_abs_mask]   /* tau in ymm11 */

    /* ck = 1 + tau/(bk+eps) */
    vaddpd ymm8, ymm8, [const_eps]
    vaddpd ymm9, ymm9, [const_eps]
    vaddpd ymm10, ymm10, [const_eps]
    vdivpd ymm8, ymm11, ymm8
    vdivpd ymm9, ymm11, ymm9
    vdivpd ymm10, ymm11, ymm10
    vaddpd ymm8, ymm8, ymm6     /* c1 */
    vaddpd ymm9, ymm9, ymm6     /* c2 */
    vaddpd ymm10, ymm10, ymm6   /* c3 */

    /* Save c1,c2,c3 for left face (will be needed after r computation) */
    vmovapd ymm12, ymm8
    vmovapd ymm13, ymm9
    vmovapd ymm14, ymm10

    /* Right face weights: d = (0.1, 0.6, 0.3) */
    vmovapd ymm11, ymm8
    vmulpd ymm11, ymm11, [const_d1_right]   /* a1 */
    vmovapd ymm8, ymm9
    vmulpd ymm8, ymm8, [const_d2_right]     /* a2 */
    vmovapd ymm9, ymm10
    vmulpd ymm9, ymm9, [const_d3_right]     /* a3 */
    vaddpd ymm10, ymm11, ymm8
    vaddpd ymm10, ymm10, ymm9               /* sum in ymm10 */
    vdivpd ymm11, ymm11, ymm10              /* w1 */
    vdivpd ymm8, ymm8, ymm10                /* w2 */
    vdivpd ymm9, ymm9, ymm10                /* w3 */

    /* Compute r */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 */
    vmovapd ymm10, ymm0
    vaddpd ymm10, ymm10, ymm10        /* 2*s0 */
    vmovapd ymm14, ymm1
    vmulpd ymm14, ymm14, [const_seven] /* 7*s1 */
    vsubpd ymm10, ymm10, ymm14        /* 2*s0 -7*s1 */
    vmovapd ymm14, ymm2
    vmulpd ymm14, ymm14, [const_eleven] /* 11*s2 */
    vaddpd ymm10, ymm10, ymm14
    vmulpd ymm10, ymm10, [const_1_6]  /* term1 */

    /* term2 = (-s1 +5*s2 +2*s3)/6 */
    vxorpd ymm14, ymm1, [const_sign_mask] /* -s1 */
    vmovapd ymm15, ymm2
    vmulpd ymm15, ymm15, [const_five]     /* 5*s2 */
    vaddpd ymm14, ymm14, ymm15            /* -s1 +5*s2 */
    vmovapd ymm15, ymm3
    vaddpd ymm15, ymm15, ymm15            /* 2*s3 */
    vaddpd ymm14, ymm14, ymm15
    vmulpd ymm14, ymm14, [const_1_6]      /* term2 */

    /* term3 = (2*s2 +5*s3 -s4)/6 */
    vmovapd ymm15, ymm2
    vaddpd ymm15, ymm15, ymm15            /* 2*s2 */
    vmovapd ymm5, ymm3
    vmulpd ymm5, ymm5, [const_five]       /* 5*s3 */
    vaddpd ymm15, ymm15, ymm5
    vsubpd ymm15, ymm15, ymm4
    vmulpd ymm15, ymm15, [const_1_6]      /* term3 */

    /* r = w1*term1 + w2*term2 + w3*term3 */
    vmulpd ymm10, ymm10, ymm11            /* w1*term1 */
    vmulpd ymm14, ymm14, ymm8             /* w2*term2 */
    vmulpd ymm15, ymm15, ymm9             /* w3*term3 */
    vaddpd ymm10, ymm10, ymm14
    vaddpd ymm10, ymm10, ymm15            /* r in ymm10 */

    /* Save r to ymm8 (free up ymm10 for left weights) */
    vmovapd ymm8, ymm10

    /* Restore c1,c2,c3 from ymm12,13,14 */
    vmovapd ymm9, ymm12
    vmovapd ymm10, ymm13
    vmovapd ymm11, ymm14

    /* Left face weights: d = (0.3, 0.6, 0.1) */
    vmulpd ymm9, ymm9, [const_d1_left]    /* a1_left */
    vmulpd ymm10, ymm10, [const_d2_left]  /* a2_left */
    vmulpd ymm11, ymm11, [const_d3_left]  /* a3_left */
    vaddpd ymm12, ymm9, ymm10
    vaddpd ymm12, ymm12, ymm11            /* sum in ymm12 */
    vdivpd ymm9, ymm9, ymm12              /* w1_left */
    vdivpd ymm10, ymm10, ymm12            /* w2_left */
    vdivpd ymm11, ymm11, ymm12            /* w3_left */

    /* Compute l using accumulation */
    /* term1_left = (-s0 +5*s1 +2*s2)/6 */
    vxorpd ymm12, ymm0, [const_sign_mask] /* -s0 */
    vmovapd ymm13, ymm1
    vmulpd ymm13, ymm13, [const_five]     /* 5*s1 */
    vaddpd ymm12, ymm12, ymm13
    vmovapd ymm13, ymm2
    vaddpd ymm13, ymm13, ymm13            /* 2*s2 */
    vaddpd ymm12, ymm12, ymm13
    vmulpd ymm12, ymm12, [const_1_6]      /* term1_left */
    vmulpd ymm12, ymm12, ymm9             /* w1_left * term1_left */
    vmovapd ymm14, ymm12                  /* accumulator for l */

    /* term2_left = (2*s1 +5*s2 -s3)/6 */
    vmovapd ymm12, ymm1
    vaddpd ymm12, ymm12, ymm12            /* 2*s1 */
    vmovapd ymm13, ymm2
    vmulpd ymm13, ymm13, [const_five]     /* 5*s2 */
    vaddpd ymm12, ymm12, ymm13
    vsubpd ymm12, ymm12, ymm3
    vmulpd ymm12, ymm12, [const_1_6]      /* term2_left */
    vmulpd ymm12, ymm12, ymm10            /* w2_left * term2_left */
    vaddpd ymm14, ymm14, ymm12

    /* term3_left = (11*s2 -7*s3 +2*s4)/6 */
    vmovapd ymm12, ymm2
    vmulpd ymm12, ymm12, [const_eleven]   /* 11*s2 */
    vmovapd ymm13, ymm3
    vmulpd ymm13, ymm13, [const_seven]    /* 7*s3 */
    vsubpd ymm12, ymm12, ymm13
    vmovapd ymm13, ymm4
    vaddpd ymm13, ymm13, ymm13            /* 2*s4 */
    vaddpd ymm12, ymm12, ymm13
    vmulpd ymm12, ymm12, [const_1_6]      /* term3_left */
    vmulpd ymm12, ymm12, ymm11            /* w3_left * term3_left */
    vaddpd ymm14, ymm14, ymm12            /* l in ymm14 */

    /* Flattening: reload f from xmm12 */
    vbroadcastsd ymm15, xmm12
    vsubpd ymm9, ymm6, ymm15              /* 1-f in ymm9 */

    /* r = f*r + (1-f)*s2 */
    vmulpd ymm8, ymm8, ymm15
    vmulpd ymm10, ymm2, ymm9
    vaddpd ymm8, ymm8, ymm10              /* r in ymm8 */

    /* l = f*l + (1-f)*s2 */
    vmulpd ymm14, ymm14, ymm15
    vmulpd ymm10, ymm2, ymm9
    vaddpd ymm14, ymm14, ymm10            /* l in ymm14 */

    /* Monotonicity fix */
    vsubpd ymm10, ymm8, ymm2              /* r - s2 */
    vsubpd ymm11, ymm2, ymm14             /* s2 - l */
    vmulpd ymm10, ymm10, ymm11
    vcmppd ymm10, ymm10, ymm7, 2          /* mask = (r-s2)*(s2-l) <= 0 */
    vblendvpd ymm8, ymm8, ymm2, ymm10     /* r = mask ? s2 : r */
    vblendvpd ymm14, ymm14, ymm2, ymm10   /* l = mask ? s2 : l */

    /* Store variables 0-3 */
    vmovupd [r13], ymm14                  /* qm[7*i+0..3] = l */
    vmovupd [r14], ymm8                   /* qp[7*i+0..3] = r */

    /* ---------- Scalar part for variables 4,5,6 ---------- */
    /* Compute 1-f scalar */
    movsd xmm13, [sc_one]
    subsd xmm13, xmm12                    /* 1-f */

    mov rcx, 4
.loop_v:
    mov rax, rcx
    shl rax, 3                            /* offset = v*8 */

    /* Load s0..s4 */
    movsd xmm0, [r12 + rax]
    movsd xmm1, [r12 + 56 + rax]
    movsd xmm2, [r12 + 112 + rax]
    movsd xmm3, [r12 + 168 + rax]
    movsd xmm4, [r12 + 224 + rax]

    /* b1 */
    movsd xmm5, xmm1
    addsd xmm5, xmm5
    movsd xmm6, xmm0
    subsd xmm6, xmm5
    addsd xmm6, xmm2                      /* t1 */
    movsd xmm5, xmm1
    mulsd xmm5, [sc_four]
    movsd xmm7, xmm0
    subsd xmm7, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, [sc_three]
    addsd xmm7, xmm5                      /* t2 */
    mulsd xmm6, xmm6
    mulsd xmm7, xmm7
    mulsd xmm6, [sc_13_12]
    mulsd xmm7, [sc_1_4]
    addsd xmm6, xmm7                      /* b1 in xmm6 */

    /* b2 */
    movsd xmm5, xmm2
    addsd xmm5, xmm5
    movsd xmm7, xmm1
    subsd xmm7, xmm5
    addsd xmm7, xmm3                      /* t1 */
    movsd xmm5, xmm1
    subsd xmm5, xmm3                      /* t2 */
    mulsd xmm7, xmm7
    mulsd xmm5, xmm5
    mulsd xmm7, [sc_13_12]
    mulsd xmm5, [sc_1_4]
    addsd xmm7, xmm5                      /* b2 in xmm7 */

    /* b3 */
    movsd xmm5, xmm3
    addsd xmm5, xmm5
    movsd xmm8, xmm2
    subsd xmm8, xmm5
    addsd xmm8, xmm4                      /* t1 */
    movsd xmm5, xmm2
    mulsd xmm5, [sc_three]
    movsd xmm9, xmm3
    mulsd xmm9, [sc_four]
    subsd xmm5, xmm9
    addsd xmm5, xmm4                      /* t2 */
    mulsd xmm8, xmm8
    mulsd xmm5, xmm5
    mulsd xmm8, [sc_13_12]
    mulsd xmm5, [sc_1_4]
    addsd xmm8, xmm5                      /* b3 in xmm8 */

    /* tau = |b1 - b3| */
    movsd xmm9, xmm6
    subsd xmm9, xmm8
    andpd xmm9, [sc_abs_mask]             /* tau */

    /* ck = 1 + tau/(bk+eps) */
    addsd xmm6, [sc_eps]
    addsd xmm7, [sc_eps]
    addsd xmm8, [sc_eps]
    movsd xmm10, xmm9
    divsd xmm10, xmm6
    addsd xmm10, [sc_one]                 /* c1 */
    movsd xmm11, xmm9
    divsd xmm11, xmm7
    addsd xmm11, [sc_one]                 /* c2 */
    movsd xmm14, xmm9
    divsd xmm14, xmm8
    addsd xmm14, [sc_one]                 /* c3 */

    /* Save c1,c2,c3 to stack */
    movsd [rsp+336], xmm10
    movsd [rsp+344], xmm11
    movsd [rsp+352], xmm14

    /* Right face weights */
    movsd xmm5, xmm10
    mulsd xmm5, [sc_d1_right]             /* a1 */
    movsd xmm6, xmm11
    mulsd xmm6, [sc_d2_right]             /* a2 */
    movsd xmm7, xmm14
    mulsd xmm7, [sc_d3_right]             /* a3 */
    movsd xmm8, xmm5
    movsd xmm9, xmm6
    movsd xmm10, xmm7
    addsd xmm8, xmm9
    addsd xmm8, xmm10                     /* sum */
    divsd xmm5, xmm8                      /* w1 */
    divsd xmm6, xmm8                      /* w2 */
    divsd xmm7, xmm8                      /* w3 */

    /* Compute r */
    /* term1 */
    movsd xmm8, xmm0
    addsd xmm8, xmm8
    movsd xmm9, xmm1
    mulsd xmm9, [sc_seven]
    subsd xmm8, xmm9
    movsd xmm9, xmm2
    mulsd xmm9, [sc_eleven]
    addsd xmm8, xmm9
    mulsd xmm8, [sc_1_6]                  /* term1 */
    mulsd xmm8, xmm5                      /* w1*term1 */

    /* term2 */
    movsd xmm9, xmm1
    xorpd xmm9, [sc_sign_mask]            /* -s1 */
    movsd xmm10, xmm2
    mulsd xmm10, [sc_five]
    addsd xmm9, xmm10
    movsd xmm10, xmm3
    addsd xmm10, xmm10
    addsd xmm9, xmm10
    mulsd xmm9, [sc_1_6]                  /* term2 */
    mulsd xmm9, xmm6
    addsd xmm8, xmm9

    /* term3 */
    movsd xmm9, xmm2
    addsd xmm9, xmm9
    movsd xmm10, xmm3
    mulsd xmm10, [sc_five]
    addsd xmm9, xmm10
    subsd xmm9, xmm4
    mulsd xmm9, [sc_1_6]                  /* term3 */
    mulsd xmm9, xmm7
    addsd xmm8, xmm9                      /* r in xmm8 */

    /* Left face weights: restore c1,c2,c3 */
    movsd xmm10, [rsp+336]
    movsd xmm11, [rsp+344]
    movsd xmm14, [rsp+352]
    movsd xmm5, xmm10
    mulsd xmm5, [sc_d1_left]
    movsd xmm6, xmm11
    mulsd xmm6, [sc_d2_left]
    movsd xmm7, xmm14
    mulsd xmm7, [sc_d3_left]
    movsd xmm9, xmm5
    movsd xmm10, xmm6
    movsd xmm11, xmm7
    addsd xmm9, xmm10
    addsd xmm9, xmm11                     /* sum */
    divsd xmm5, xmm9                      /* w1_left */
    divsd xmm6, xmm9                      /* w2_left */
    divsd xmm7, xmm9                      /* w3_left */

    /* Compute l */
    /* term1_left */
    movsd xmm9, xmm0
    xorpd xmm9, [sc_sign_mask]            /* -s0 */
    movsd xmm10, xmm1
    mulsd xmm10, [sc_five]
    addsd xmm9, xmm10
    movsd xmm10, xmm2
    addsd xmm10, xmm10
    addsd xmm9, xmm10
    mulsd xmm9, [sc_1_6]                  /* term1_left */
    mulsd xmm9, xmm5                      /* w1_left*term1_left */

    /* term2_left */
    movsd xmm10, xmm1
    addsd xmm10, xmm10
    movsd xmm11, xmm2
    mulsd xmm11, [sc_five]
    addsd xmm10, xmm11
    subsd xmm10, xmm3
    mulsd xmm10, [sc_1_6]                 /* term2_left */
    mulsd xmm10, xmm6
    addsd xmm9, xmm10

    /* term3_left */
    movsd xmm10, xmm2
    mulsd xmm10, [sc_eleven]
    movsd xmm11, xmm3
    mulsd xmm11, [sc_seven]
    subsd xmm10, xmm11
    movsd xmm11, xmm4
    addsd xmm11, xmm11
    addsd xmm10, xmm11
    mulsd xmm10, [sc_1_6]                 /* term3_left */
    mulsd xmm10, xmm7
    addsd xmm9, xmm10                     /* l in xmm9 */

    /* Flattening */
    mulsd xmm8, xmm12                     /* f*r */
    movsd xmm10, xmm2
    mulsd xmm10, xmm13                    /* (1-f)*s2 */
    addsd xmm8, xmm10                     /* r */

    mulsd xmm9, xmm12                     /* f*l */
    movsd xmm10, xmm2
    mulsd xmm10, xmm13                    /* (1-f)*s2 */
    addsd xmm9, xmm10                     /* l */

    /* Monotonicity fix */
    movsd xmm10, xmm8
    subsd xmm10, xmm2                     /* r - s2 */
    movsd xmm11, xmm2
    subsd xmm11, xmm9                     /* s2 - l */
    mulsd xmm10, xmm11
    comisd xmm10, [sc_zero]
    jbe .mono_fix
    jmp .store_scalar
.mono_fix:
    movsd xmm8, xmm2
    movsd xmm9, xmm2
.store_scalar:
    movsd [r13 + rax], xmm9               /* qm */
    movsd [r14 + rax], xmm8               /* qp */

    inc rcx
    cmp rcx, 7
    jl .loop_v

    /* ---------- Clamping density (var0) and pressure (var4) ---------- */
    /* Load smalldens, smallpres from stack */
    movsd xmm10, [rsp+320]
    movsd xmm11, [rsp+328]

    /* qm density */
    movsd xmm0, [r13]
    maxsd xmm0, xmm10
    movsd [r13], xmm0
    /* qp density */
    movsd xmm0, [r14]
    maxsd xmm0, xmm10
    movsd [r14], xmm0
    /* qm pressure */
    movsd xmm0, [r13 + 32]
    maxsd xmm0, xmm11
    movsd [r13 + 32], xmm0
    /* qp pressure */
    movsd xmm0, [r14 + 32]
    maxsd xmm0, xmm11
    movsd [r14 + 32], xmm0

    /* Next cell */
    add rbx, 1
    add r12, 56
    add r13, 56
    add r14, 56
    jmp .loop_i

.end_loop:
    /* Restore YMM6-YMM15 */
    vmovupd ymm6, [rsp]
    vmovupd ymm7, [rsp+32]
    vmovupd ymm8, [rsp+64]
    vmovupd ymm9, [rsp+96]
    vmovupd ymm10, [rsp+128]
    vmovupd ymm11, [rsp+160]
    vmovupd ymm12, [rsp+192]
    vmovupd ymm13, [rsp+224]
    vmovupd ymm14, [rsp+256]
    vmovupd ymm15, [rsp+288]
    add rsp, 384

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.size spark_weno, .-spark_weno
