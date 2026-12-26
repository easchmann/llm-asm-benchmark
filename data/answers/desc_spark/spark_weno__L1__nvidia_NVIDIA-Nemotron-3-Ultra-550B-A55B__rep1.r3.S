.section .rodata
.align 16
const_13_12:    .double 1.0833333333333333
const_1_4:      .double 0.25
const_1_6:      .double 0.16666666666666666
const_1e_36:    .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_7:        .double 7.0
const_11:       .double 11.0
const_1:        .double 1.0
const_0:        .double 0.0
const_m1:       .double -1.0
const_6:        .double 6.0
const_abs_mask: .quad   0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* Prologue: save callee-saved general registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack space:
     * 160 bytes for saving XMM6-XMM15 (10 registers * 16 bytes)
     * 16 bytes for smalldens and smallpres
     * 64 bytes for temporaries (c1, c2, c3, r, etc.)
     * Total = 240 bytes (16-byte aligned) */
    subq    $240, %rsp

    /* Save callee-saved XMM registers (XMM6-XMM15) */
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    /* Store smalldens and smallpres (passed in xmm0, xmm1) to stack */
    movsd   %xmm0, 160(%rsp)    /* smalldens */
    movsd   %xmm1, 168(%rsp)    /* smallpres */

    /* Move arguments to non-volatile registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* q */
    movq    %rdx, %r14          /* flat */
    movq    %rcx, %r15          /* qm */
    movq    %r8, %r10           /* qp */

    /* rbx = loop index i */
    xorq    %rbx, %rbx

.loop_cell:
    cmpq    %r12, %rbx
    jge     .done

    /* Load flat[i] -> xmm8 (f), compute 1-f -> xmm9 */
    movsd   (%r14, %rbx, 8), %xmm8
    movsd   const_1(%rip), %xmm9
    subsd   %xmm8, %xmm9

    /* Compute base addresses for the 5-point stencil (v=0) */
    movq    %rbx, %rax
    imulq   $56, %rax                  /* 56*i */
    addq    %r13, %rax                 /* q + 56*i */
    addq    $112, %rax                 /* s2_v0 = q + 56*i + 112 (cell i) */
    leaq    -112(%rax), %rcx           /* s0_v0 (cell i-2) */
    leaq    -56(%rax), %rdx            /* s1_v0 (cell i-1) */
    leaq    56(%rax), %rsi             /* s3_v0 (cell i+1) */
    leaq    112(%rax), %rdi            /* s4_v0 (cell i+2) */

    /* qm_base = qm + 56*i, qp_base = qp + 56*i */
    movq    %rbx, %r8
    imulq   $56, %r8
    addq    %r15, %r8
    movq    %rbx, %r9
    imulq   $56, %r9
    addq    %r10, %r9

    /* Variable loop v = 0..6 */
    xorq    %r11, %r11

.loop_var:
    /* Load s0..s4 for variable v */
    movsd   (%rcx, %r11, 8), %xmm0
    movsd   (%rdx, %r11, 8), %xmm1
    movsd   (%rax, %r11, 8), %xmm2
    movsd   (%rsi, %r11, 8), %xmm3
    movsd   (%rdi, %r11, 8), %xmm4

    /* ---------- WENO computation ---------- */

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm5
    mulsd   const_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5               /* b1 in xmm5 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   const_13_12(%rip), %xmm6
    mulsd   const_1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6               /* b2 in xmm6 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   %xmm2, %xmm12
    addsd   %xmm2, %xmm12
    addsd   %xmm2, %xmm12              /* 3*s2 */
    subsd   %xmm3, %xmm12
    subsd   %xmm3, %xmm12
    subsd   %xmm3, %xmm12
    subsd   %xmm3, %xmm12              /* 3*s2 - 4*s3 */
    addsd   %xmm4, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   const_13_12(%rip), %xmm7
    mulsd   const_1_4(%rip), %xmm12
    addsd   %xmm12, %xmm7              /* b3 in xmm7 */

    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm12
    subsd   %xmm7, %xmm12
    andpd   const_abs_mask(%rip), %xmm12   /* tau in xmm12 */

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   %xmm5, %xmm13
    addsd   const_1e_36(%rip), %xmm13
    movsd   %xmm12, %xmm14
    divsd   %xmm13, %xmm14
    addsd   const_1(%rip), %xmm14          /* c1 in xmm14 */

    /* c2 = 1 + tau/(b2+1e-36) */
    movsd   %xmm6, %xmm13
    addsd   const_1e_36(%rip), %xmm13
    movsd   %xmm12, %xmm15
    divsd   %xmm13, %xmm15
    addsd   const_1(%rip), %xmm15          /* c2 in xmm15 */

    /* c3 = 1 + tau/(b3+1e-36) */
    movsd   %xmm7, %xmm13
    addsd   const_1e_36(%rip), %xmm13
    divsd   %xmm13, %xmm12
    addsd   const_1(%rip), %xmm12          /* c3 in xmm12 */

    /* Move c1,c2,c3 to xmm5,xmm6,xmm7 and save to stack (temporaries at 176(%rsp)) */
    movsd   %xmm14, %xmm5
    movsd   %xmm15, %xmm6
    movsd   %xmm12, %xmm7
    movsd   %xmm5, 176(%rsp)
    movsd   %xmm6, 184(%rsp)
    movsd   %xmm7, 192(%rsp)

    /* ---- Right face weights (d = 0.1, 0.6, 0.3) ---- */
    movsd   %xmm5, %xmm12
    mulsd   const_0_1(%rip), %xmm12        /* a1 */
    movsd   %xmm6, %xmm13
    mulsd   const_0_6(%rip), %xmm13        /* a2 */
    movsd   %xmm7, %xmm14
    mulsd   const_0_3(%rip), %xmm14        /* a3 */
    movsd   %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15                 /* sum */
    divsd   %xmm15, %xmm12                 /* w1 */
    divsd   %xmm15, %xmm13                 /* w2 */
    divsd   %xmm15, %xmm14                 /* w3 */
    /* w1 in xmm12, w2 in xmm13, w3 in xmm14 */

    /* ---- Compute r (right face) ---- */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 * w1 */
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5                   /* 2*s0 */
    movsd   %xmm1, %xmm15
    mulsd   const_7(%rip), %xmm15          /* 7*s1 */
    subsd   %xmm15, %xmm5
    movsd   %xmm2, %xmm15
    mulsd   const_11(%rip), %xmm15         /* 11*s2 */
    addsd   %xmm15, %xmm5
    divsd   const_6(%rip), %xmm5
    mulsd   %xmm12, %xmm5                  /* * w1 */

    /* term2 = (-s1+5*s2+2*s3)/6 * w2 */
    movsd   %xmm1, %xmm15
    mulsd   const_m1(%rip), %xmm15         /* -s1 */
    movsd   %xmm2, %xmm6
    mulsd   const_5(%rip), %xmm6           /* 5*s2 */
    addsd   %xmm6, %xmm15
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6                   /* 2*s3 */
    addsd   %xmm6, %xmm15
    divsd   const_6(%rip), %xmm15
    mulsd   %xmm13, %xmm15                 /* * w2 */

    /* term3 = (2*s2+5*s3 -s4)/6 * w3 */
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6                   /* 2*s2 */
    movsd   %xmm3, %xmm7
    mulsd   const_5(%rip), %xmm7           /* 5*s3 */
    addsd   %xmm7, %xmm6
    subsd   %xmm4, %xmm6                   /* -s4 */
    divsd   const_6(%rip), %xmm6
    mulsd   %xmm14, %xmm6                  /* * w3 */

    /* r = term1 + term2 + term3 */
    addsd   %xmm15, %xmm5
    addsd   %xmm6, %xmm5                   /* r in xmm5 */
    movsd   %xmm5, 200(%rsp)               /* save r */

    /* ---- Left face weights (d = 0.3, 0.6, 0.1) ---- */
    movsd   176(%rsp), %xmm5               /* reload c1 */
    movsd   184(%rsp), %xmm6               /* reload c2 */
    movsd   192(%rsp), %xmm7               /* reload c3 */

    movsd   %xmm5, %xmm12
    mulsd   const_0_3(%rip), %xmm12        /* a1 */
    movsd   %xmm6, %xmm14
    mulsd   const_0_6(%rip), %xmm14        /* a2 */
    movsd   %xmm7, %xmm15
    mulsd   const_0_1(%rip), %xmm15        /* a3 */
    movsd   %xmm12, %xmm5
    addsd   %xmm14, %xmm5
    addsd   %xmm15, %xmm5                  /* sum */
    divsd   %xmm5, %xmm12                  /* w1 */
    divsd   %xmm5, %xmm14                  /* w2 */
    divsd   %xmm5, %xmm15                  /* w3 */
    /* w1 in xmm12, w2 in xmm14, w3 in xmm15 */

    /* ---- Compute l (left face) ---- */
    /* term1 = (-s0+5*s1+2*s2)/6 * w1 */
    movsd   %xmm0, %xmm5
    mulsd   const_m1(%rip), %xmm5          /* -s0 */
    movsd   %xmm1, %xmm6
    mulsd   const_5(%rip), %xmm6           /* 5*s1 */
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6                   /* 2*s2 */
    addsd   %xmm6, %xmm5
    divsd   const_6(%rip), %xmm5
    mulsd   %xmm12, %xmm5                  /* * w1 */

    /* term2 = (2*s1+5*s2 -s3)/6 * w2 */
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6                   /* 2*s1 */
    movsd   %xmm2, %xmm7
    mulsd   const_5(%rip), %xmm7           /* 5*s2 */
    addsd   %xmm7, %xmm6
    subsd   %xmm3, %xmm6                   /* -s3 */
    divsd   const_6(%rip), %xmm6
    mulsd   %xmm14, %xmm6                  /* * w2 */

    /* term3 = (11*s2 -7*s3 +2*s4)/6 * w3 */
    movsd   %xmm2, %xmm7
    mulsd   const_11(%rip), %xmm7          /* 11*s2 */
    movsd   %xmm3, %xmm13
    mulsd   const_7(%rip), %xmm13          /* 7*s3 */
    subsd   %xmm13, %xmm7
    movsd   %xmm4, %xmm13
    addsd   %xmm4, %xmm13                  /* 2*s4 */
    addsd   %xmm13, %xmm7
    divsd   const_6(%rip), %xmm7
    mulsd   %xmm15, %xmm7                  /* * w3 */

    /* l = term1 + term2 + term3 */
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5                   /* l in xmm5 */

    /* ---- Apply flat factor ---- */
    movsd   200(%rsp), %xmm13              /* reload r */

    /* r = f*r + (1-f)*s2 */
    movsd   %xmm13, %xmm14
    mulsd   %xmm8, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm13

    /* l = f*l + (1-f)*s2 */
    movsd   %xmm5, %xmm14
    mulsd   %xmm8, %xmm5
    movsd   %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm5

    /* ---- Monotonicity fix: if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 ---- */
    movsd   %xmm13, %xmm14
    subsd   %xmm2, %xmm14                  /* r - s2 */
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6                   /* s2 - l */
    mulsd   %xmm6, %xmm14
    ucomisd const_0(%rip), %xmm14
    jbe     .set_to_s2
    jmp     .after_condition
.set_to_s2:
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm5
.after_condition:

    /* ---- Store results ---- */
    movsd   %xmm13, (%r9, %r11, 8)         /* qp[7*i+v] */
    movsd   %xmm5, (%r8, %r11, 8)          /* qm[7*i+v] */

    /* Next variable */
    incq    %r11
    cmpq    $7, %r11
    jl      .loop_var

    /* ---- Clamp density (v=0) and pressure (v=4) ---- */
    /* Load smalldens and smallpres from stack */
    movsd   160(%rsp), %xmm10              /* smalldens */
    movsd   168(%rsp), %xmm11              /* smallpres */

    /* density at offset 0 */
    movsd   (%r8), %xmm0
    maxsd   %xmm10, %xmm0
    movsd   %xmm0, (%r8)
    movsd   (%r9), %xmm0
    maxsd   %xmm10, %xmm0
    movsd   %xmm0, (%r9)
    /* pressure at offset 32 (4*8) */
    movsd   32(%r8), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 32(%r8)
    movsd   32(%r9), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 32(%r9)

    /* Next cell */
    incq    %rbx
    jmp     .loop_cell

.done:
    /* Restore XMM registers */
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15

    /* Restore stack and registers */
    addq    $240, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_weno, .-spark_weno
