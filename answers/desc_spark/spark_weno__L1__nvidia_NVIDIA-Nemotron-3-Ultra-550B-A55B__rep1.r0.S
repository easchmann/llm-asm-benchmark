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
const_abs_mask: .quad   0x7fffffffffffffff

.section .text
.global spark_weno
.type spark_weno, @function
spark_weno:
    /* Load 7th argument (qp) from stack before pushing callee-saved regs */
    mov     r10, [rsp + 48]          /* qp */

    /* Save callee-saved registers */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    /* Allocate 64 bytes of stack space for temporaries */
    sub     rsp, 64

    /* Move arguments to non-volatile registers */
    mov     r12, rdi                 /* n */
    mov     r13, rsi                 /* q */
    mov     r14, rdx                 /* flat */
    movsd   xmm10, rcx               /* smalldens */
    movsd   xmm11, r8                /* smallpres */
    mov     r15, r9                  /* qm */

    /* rbx = loop index i */
    xor     rbx, rbx

.loop_cell:
    cmp     rbx, r12
    jge     .done

    /* Load flat[i] -> xmm8 (f), compute 1-f -> xmm9 */
    movsd   xmm8, [r14 + rbx*8]
    movsd   xmm9, [rel const_1]
    subsd   xmm9, xmm8

    /* Compute base addresses for the 5-point stencil (v=0) */
    mov     rax, rbx
    imul    rax, 56                  /* 56*i */
    add     rax, r13                 /* q + 56*i */
    add     rax, 112                 /* s2_v0 = q + 56*i + 112 */
    lea     rcx, [rax - 112]         /* s0_v0 */
    lea     rdx, [rax - 56]          /* s1_v0 */
    lea     rsi, [rax + 56]          /* s3_v0 */
    lea     rdi, [rax + 112]         /* s4_v0 */

    /* qm_base = qm + 56*i, qp_base = qp + 56*i */
    mov     r8, rbx
    imul    r8, 56
    add     r8, r15
    mov     r9, rbx
    imul    r9, 56
    add     r9, r10

    /* Variable loop v = 0..6 */
    xor     r11, r11

.loop_var:
    /* Load s0..s4 for variable v */
    movsd   xmm0, [rcx + r11*8]
    movsd   xmm1, [rdx + r11*8]
    movsd   xmm2, [rax + r11*8]
    movsd   xmm3, [rsi + r11*8]
    movsd   xmm4, [rdi + r11*8]

    /* ---------- WENO computation ---------- */

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   xmm5, xmm0
    subsd   xmm5, xmm1
    subsd   xmm5, xmm1
    addsd   xmm5, xmm2
    mulsd   xmm5, xmm5
    movsd   xmm6, xmm0
    subsd   xmm6, xmm1
    subsd   xmm6, xmm1
    subsd   xmm6, xmm1
    subsd   xmm6, xmm1
    addsd   xmm6, xmm2
    addsd   xmm6, xmm2
    addsd   xmm6, xmm2
    mulsd   xmm6, xmm6
    mulsd   xmm5, [rel const_13_12]
    mulsd   xmm6, [rel const_1_4]
    addsd   xmm5, xmm6               /* b1 in xmm5 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   xmm6, xmm1
    subsd   xmm6, xmm2
    subsd   xmm6, xmm2
    addsd   xmm6, xmm3
    mulsd   xmm6, xmm6
    movsd   xmm7, xmm1
    subsd   xmm7, xmm3
    mulsd   xmm7, xmm7
    mulsd   xmm6, [rel const_13_12]
    mulsd   xmm7, [rel const_1_4]
    addsd   xmm6, xmm7               /* b2 in xmm6 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   xmm7, xmm2
    subsd   xmm7, xmm3
    subsd   xmm7, xmm3
    addsd   xmm7, xmm4
    mulsd   xmm7, xmm7
    movsd   xmm12, xmm2
    addsd   xmm12, xmm2
    addsd   xmm12, xmm2              /* 3*s2 */
    subsd   xmm12, xmm3
    subsd   xmm12, xmm3
    subsd   xmm12, xmm3
    subsd   xmm12, xmm3              /* 3*s2 - 4*s3 */
    addsd   xmm12, xmm4
    mulsd   xmm12, xmm12
    mulsd   xmm7, [rel const_13_12]
    mulsd   xmm12, [rel const_1_4]
    addsd   xmm7, xmm12              /* b3 in xmm7 */

    /* tau = |b1 - b3| */
    movsd   xmm12, xmm5
    subsd   xmm12, xmm7
    andpd   xmm12, [rel const_abs_mask]   /* tau in xmm12 */

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   xmm13, xmm5
    addsd   xmm13, [rel const_1e_36]
    movsd   xmm14, xmm12
    divsd   xmm14, xmm13
    addsd   xmm14, [rel const_1]          /* c1 in xmm14 */

    /* c2 = 1 + tau/(b2+1e-36) */
    movsd   xmm13, xmm6
    addsd   xmm13, [rel const_1e_36]
    movsd   xmm15, xmm12
    divsd   xmm15, xmm13
    addsd   xmm15, [rel const_1]          /* c2 in xmm15 */

    /* c3 = 1 + tau/(b3+1e-36) */
    movsd   xmm13, xmm7
    addsd   xmm13, [rel const_1e_36]
    divsd   xmm12, xmm13
    addsd   xmm12, [rel const_1]          /* c3 in xmm12 */

    /* Move c1,c2,c3 to xmm5,xmm6,xmm7 and save to stack */
    movsd   xmm5, xmm14
    movsd   xmm6, xmm15
    movsd   xmm7, xmm12
    movsd   [rsp], xmm5
    movsd   [rsp+8], xmm6
    movsd   [rsp+16], xmm7

    /* ---- Right face weights (d = 0.1, 0.6, 0.3) ---- */
    movsd   xmm12, xmm5
    mulsd   xmm12, [rel const_0_1]        /* a1 */
    movsd   xmm13, xmm6
    mulsd   xmm13, [rel const_0_6]        /* a2 */
    movsd   xmm14, xmm7
    mulsd   xmm14, [rel const_0_3]        /* a3 */
    movsd   xmm15, xmm12
    addsd   xmm15, xmm13
    addsd   xmm15, xmm14                  /* sum */
    divsd   xmm12, xmm15                  /* w1 */
    divsd   xmm13, xmm15                  /* w2 */
    divsd   xmm14, xmm15                  /* w3 */
    /* w1 in xmm12, w2 in xmm13, w3 in xmm14 */

    /* ---- Compute r (right face) ---- */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 * w1 */
    movsd   xmm5, xmm0
    addsd   xmm5, xmm0                    /* 2*s0 */
    movsd   xmm15, xmm1
    mulsd   xmm15, [rel const_7]          /* 7*s1 */
    subsd   xmm5, xmm15
    movsd   xmm15, xmm2
    mulsd   xmm15, [rel const_11]         /* 11*s2 */
    addsd   xmm5, xmm15
    divsd   xmm5, [rel const_6]
    mulsd   xmm5, xmm12                   /* * w1 */

    /* term2 = (-s1+5*s2+2*s3)/6 * w2 */
    movsd   xmm15, xmm1
    mulsd   xmm15, [rel const_m1]         /* -s1 */
    movsd   xmm6, xmm2
    mulsd   xmm6, [rel const_5]           /* 5*s2 */
    addsd   xmm15, xmm6
    movsd   xmm6, xmm3
    addsd   xmm6, xmm6                    /* 2*s3 */
    addsd   xmm15, xmm6
    divsd   xmm15, [rel const_6]
    mulsd   xmm15, xmm13                  /* * w2 */

    /* term3 = (2*s2+5*s3 -s4)/6 * w3 */
    movsd   xmm6, xmm2
    addsd   xmm6, xmm6                    /* 2*s2 */
    movsd   xmm7, xmm3
    mulsd   xmm7, [rel const_5]           /* 5*s3 */
    addsd   xmm6, xmm7
    subsd   xmm6, xmm4                    /* -s4 */
    divsd   xmm6, [rel const_6]
    mulsd   xmm6, xmm14                   /* * w3 */

    /* r = term1 + term2 + term3 */
    addsd   xmm5, xmm15
    addsd   xmm5, xmm6                    /* r in xmm5 */
    movsd   [rsp+24], xmm5                /* save r */

    /* ---- Left face weights (d = 0.3, 0.6, 0.1) ---- */
    movsd   xmm5, [rsp]                   /* reload c1 */
    movsd   xmm6, [rsp+8]                 /* reload c2 */
    movsd   xmm7, [rsp+16]                /* reload c3 */

    movsd   xmm12, xmm5
    mulsd   xmm12, [rel const_0_3]        /* a1 */
    movsd   xmm14, xmm6
    mulsd   xmm14, [rel const_0_6]        /* a2 */
    movsd   xmm15, xmm7
    mulsd   xmm15, [rel const_0_1]        /* a3 */
    movsd   xmm5, xmm12
    addsd   xmm5, xmm14
    addsd   xmm5, xmm15                   /* sum */
    divsd   xmm12, xmm5                   /* w1 */
    divsd   xmm14, xmm5                   /* w2 */
    divsd   xmm15, xmm5                   /* w3 */
    /* w1 in xmm12, w2 in xmm14, w3 in xmm15 */

    /* ---- Compute l (left face) ---- */
    /* term1 = (-s0+5*s1+2*s2)/6 * w1 */
    movsd   xmm5, xmm0
    mulsd   xmm5, [rel const_m1]          /* -s0 */
    movsd   xmm6, xmm1
    mulsd   xmm6, [rel const_5]           /* 5*s1 */
    addsd   xmm5, xmm6
    movsd   xmm6, xmm2
    addsd   xmm6, xmm6                    /* 2*s2 */
    addsd   xmm5, xmm6
    divsd   xmm5, [rel const_6]
    mulsd   xmm5, xmm12                   /* * w1 */

    /* term2 = (2*s1+5*s2 -s3)/6 * w2 */
    movsd   xmm6, xmm1
    addsd   xmm6, xmm6                    /* 2*s1 */
    movsd   xmm7, xmm2
    mulsd   xmm7, [rel const_5]           /* 5*s2 */
    addsd   xmm6, xmm7
    subsd   xmm6, xmm3                    /* -s3 */
    divsd   xmm6, [rel const_6]
    mulsd   xmm6, xmm14                   /* * w2 */

    /* term3 = (11*s2 -7*s3 +2*s4)/6 * w3 */
    movsd   xmm7, xmm2
    mulsd   xmm7, [rel const_11]          /* 11*s2 */
    movsd   xmm13, xmm3
    mulsd   xmm13, [rel const_7]          /* 7*s3 */
    subsd   xmm7, xmm13
    movsd   xmm13, xmm4
    addsd   xmm13, xmm13                  /* 2*s4 */
    addsd   xmm7, xmm13
    divsd   xmm7, [rel const_6]
    mulsd   xmm7, xmm15                   /* * w3 */

    /* l = term1 + term2 + term3 */
    addsd   xmm5, xmm6
    addsd   xmm5, xmm7                    /* l in xmm5 */

    /* ---- Apply flat factor ---- */
    movsd   xmm13, [rsp+24]               /* reload r */

    /* r = f*r + (1-f)*s2 */
    movsd   xmm14, xmm13
    mulsd   xmm13, xmm8
    movsd   xmm14, xmm2
    mulsd   xmm14, xmm9
    addsd   xmm13, xmm14

    /* l = f*l + (1-f)*s2 */
    movsd   xmm14, xmm5
    mulsd   xmm5, xmm8
    movsd   xmm14, xmm2
    mulsd   xmm14, xmm9
    addsd   xmm5, xmm14

    /* ---- Monotonicity fix: if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 ---- */
    movsd   xmm14, xmm13
    subsd   xmm14, xmm2                   /* r - s2 */
    movsd   xmm6, xmm2
    subsd   xmm6, xmm5                    /* s2 - l */
    mulsd   xmm14, xmm6
    ucomisd xmm14, [rel const_0]
    jbe     .set_to_s2
    jmp     .after_condition
.set_to_s2:
    movsd   xmm13, xmm2
    movsd   xmm5, xmm2
.after_condition:

    /* ---- Store results ---- */
    movsd   [r9 + r11*8], xmm13           /* qp[7*i+v] */
    movsd   [r8 + r11*8], xmm5            /* qm[7*i+v] */

    /* Next variable */
    inc     r11
    cmp     r11, 7
    jl      .loop_var

    /* ---- Clamp density (v=0) and pressure (v=4) ---- */
    /* density */
    movsd   xmm0, [r8]
    maxsd   xmm0, xmm10
    movsd   [r8], xmm0
    movsd   xmm0, [r9]
    maxsd   xmm0, xmm10
    movsd   [r9], xmm0
    /* pressure */
    movsd   xmm0, [r8 + 32]
    maxsd   xmm0, xmm11
    movsd   [r8 + 32], xmm0
    movsd   xmm0, [r9 + 32]
    maxsd   xmm0, xmm11
    movsd   [r9 + 32], xmm0

    /* Next cell */
    inc     rbx
    jmp     .loop_cell

.done:
    /* Restore stack and registers */
    add     rsp, 64
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size spark_weno, .-spark_weno
