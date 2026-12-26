/* ni_faceflux.S
 * x86-64 GNU assembler (AT&T syntax), SSE2/AVX scalar double implementation.
 */
    .att_syntax prefix

    .section .rodata
    .align 16
abs_mask_pd:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
c_eta:    .double 1e-99
c_085:    .double 0.85
c_10:     .double 10.0
c_075:    .double 0.75
c_2:      .double 2.0
c_one:    .double 1.0
c_half:   .double 0.5
c_1_3:    .double 0.333333333333333333
c_7_6:    .double 1.166666666666666667
c_11_6:   .double 1.833333333333333333
c_1_6:    .double 0.166666666666666667
c_5_6:    .double 0.833333333333333333
c_13_12:  .double 1.083333333333333333
c_1_4:    .double 0.25
c_4:      .double 4.0
c_3:      .double 3.0
c_eps:    .double 1e-36
c_g1p:    .double 0.1
c_g2p:    .double 0.6
c_g3p:    .double 0.3
c_g1m:    .double 0.3
c_g2m:    .double 0.6
c_g3m:    .double 0.1

    .text

    .equ OFF_tiny,      0
    .equ OFF_smalldens, 8
    .equ OFF_smallpres, 16
    .equ OFF_cvisc,     24
    .equ OFF_fA,        32
    .equ OFF_fB,        40
    .equ OFF_scratch,   48
    .equ OFF_VL,        56
    .equ OFF_VR,        112
    .equ OFF_cL,        168
    .equ OFF_cR,        176
    .equ OFF_SL,        184
    .equ OFF_SR,        192
    .equ OFF_EL,        200
    .equ OFF_ER,        208
    .equ OFF_qstar,     216
    .equ OFF_NL,        224
    .equ OFF_NR,        232
    .equ OFF_DL,        240
    .equ OFF_DR,        248
    .equ OFF_pstar,     256
    .equ OFF_FL,        264
    .equ OFF_FR,        304
    .equ OFF_UL,        344
    .equ OFF_UR,        384
    .equ OFF_UstarL,    424
    .equ OFF_UstarR,    464
    .equ OFF_FluxR,     504
    .equ FRAME_SIZE,    544

/* ---------------------------------------------------------------- */
/* FLATTEN qf, pm2,pm1,p0,pp1,pp2, gam0, u0,u1, outm                */
/* all off* are byte displacements (constants); outm is a memory op */
    .macro FLATTEN qf, pm2, pm1, p0, pp1, pp2, gam0, u0, u1, outm
    movsd   \pp1(\qf), %xmm0
    movsd   \pm1(\qf), %xmm1
    subsd   %xmm1, %xmm0
    andpd   abs_mask_pd(%rip), %xmm0        /* Delta p */

    movsd   \pp2(\qf), %xmm1
    movsd   \pm2(\qf), %xmm2
    subsd   %xmm2, %xmm1
    andpd   abs_mask_pd(%rip), %xmm1        /* |pp2-pm2| */

    movsd   c_eta(%rip), %xmm2
    maxsd   %xmm1, %xmm2                    /* denom */

    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3                    /* b_C */

    movsd   \gam0(\qf), %xmm4
    mulsd   \p0(\qf), %xmm4                 /* gamma*p */
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5                    /* Z_C */

    movsd   c_085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    mulsd   c_10(%rip), %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6
    movsd   c_one(%rip), %xmm7
    minsd   %xmm7, %xmm6                    /* a_C */

    movsd   c_075(%rip), %xmm8
    subsd   %xmm5, %xmm8
    mulsd   c_2(%rip), %xmm8
    xorpd   %xmm9, %xmm9
    maxsd   %xmm9, %xmm8
    movsd   c_one(%rip), %xmm9
    minsd   %xmm9, %xmm8                    /* t */

    maxsd   %xmm8, %xmm6                    /* candidate */

    movsd   \u1(\qf), %xmm10
    movsd   \u0(\qf), %xmm11
    comisd  %xmm11, %xmm10
    jb      7f
    movsd   c_one(%rip), %xmm6
7:
    movsd   %xmm6, \outm
    .endm

/* ---------------------------------------------------------------- */
/* RECON qf, voff, k0,k1,k2,k3,k4, fc, outp, outm                    */
    .macro RECON qf, voff, k0, k1, k2, k3, k4, fc, outp, outm
    movsd   (\k0+\voff)(\qf), %xmm0
    movsd   (\k1+\voff)(\qf), %xmm1
    movsd   (\k2+\voff)(\qf), %xmm2
    movsd   (\k3+\voff)(\qf), %xmm3
    movsd   (\k4+\voff)(\qf), %xmm4

    /* P1 */
    movsd   c_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   c_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   c_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5

    /* P2 */
    movsd   c_1_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   c_5_6(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    movsd   c_1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm7

    /* P3 */
    movsd   c_1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   c_5_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm6
    movsd   c_1_6(%rip), %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm6

    /* M1 */
    movsd   c_1_6(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    movsd   c_5_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9
    movsd   c_1_3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9

    /* M2 */
    movsd   c_1_3(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   c_5_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm8
    movsd   c_1_6(%rip), %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm8

    /* M3 */
    movsd   c_11_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   c_7_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    subsd   %xmm11, %xmm10
    movsd   c_1_3(%rip), %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10

    /* beta1 */
    movsd   %xmm0, %xmm11
    subsd   %xmm1, %xmm11
    subsd   %xmm1, %xmm11
    addsd   %xmm2, %xmm11
    mulsd   %xmm11, %xmm11
    movsd   c_13_12(%rip), %xmm12
    mulsd   %xmm11, %xmm12

    movsd   c_4(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm0, %xmm11
    subsd   %xmm13, %xmm11
    movsd   c_3(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm11
    mulsd   %xmm11, %xmm11
    movsd   c_1_4(%rip), %xmm13
    mulsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12

    /* beta2 */
    movsd   %xmm1, %xmm11
    subsd   %xmm2, %xmm11
    subsd   %xmm2, %xmm11
    addsd   %xmm3, %xmm11
    mulsd   %xmm11, %xmm11
    movsd   c_13_12(%rip), %xmm13
    mulsd   %xmm11, %xmm13

    movsd   %xmm1, %xmm11
    subsd   %xmm3, %xmm11
    mulsd   %xmm11, %xmm11
    movsd   c_1_4(%rip), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13

    /* beta3 */
    movsd   %xmm2, %xmm11
    subsd   %xmm3, %xmm11
    subsd   %xmm3, %xmm11
    addsd   %xmm4, %xmm11
    mulsd   %xmm11, %xmm11
    movsd   c_13_12(%rip), %xmm14
    mulsd   %xmm11, %xmm14

    movsd   c_3(%rip), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   c_4(%rip), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   c_1_4(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm14

    /* tau5 */
    movsd   %xmm12, %xmm11
    subsd   %xmm14, %xmm11
    andpd   abs_mask_pd(%rip), %xmm11

    /* qplus */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    movsd   %xmm12, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g1p(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm0

    movsd   %xmm13, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g2p(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm7, %xmm3
    addsd   %xmm3, %xmm0

    movsd   %xmm14, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g3p(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm0

    divsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm5            /* qplus_candidate */

    /* qminus */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    movsd   %xmm12, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g1m(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm0

    movsd   %xmm13, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g2m(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm8, %xmm3
    addsd   %xmm3, %xmm0

    movsd   %xmm14, %xmm3
    addsd   c_eps(%rip), %xmm3
    movsd   %xmm11, %xmm4
    divsd   %xmm3, %xmm4
    addsd   c_one(%rip), %xmm4
    mulsd   c_g3m(%rip), %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm4, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0

    divsd   %xmm1, %xmm0            /* qminus_candidate */

    /* blend */
    movsd   %xmm5, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   \fc, %xmm3
    addsd   %xmm2, %xmm3            /* Qp */

    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   \fc, %xmm4
    addsd   %xmm2, %xmm4            /* Qm */

    /* clamp */
    movsd   %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm6
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm6
    ja      8f
    movsd   %xmm2, %xmm3
    movsd   %xmm2, %xmm4
8:
    movsd   %xmm3, \outp
    movsd   %xmm4, \outm
    .endm

/* ---------------------------------------------------------------- */
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME_SIZE, %rsp

    movsd   %xmm0, OFF_tiny(%rsp)
    movsd   %xmm1, OFF_smalldens(%rsp)
    movsd   %xmm2, OFF_smallpres(%rsp)
    movsd   %xmm3, OFF_cvisc(%rsp)

    mov     %rsi, %r13      /* qf = q + 56*f, cell (f-3) address */
    mov     %rdx, %r14      /* sp = shock + 8*f */
    mov     %r8,  %r15      /* flux output pointer */
    mov     %rcx, %r12      /* hybrid */
    lea     1(%rdi), %r11   /* iterations = n+1 */

loop_start:
    /* ---- flattening ---- */
    FLATTEN %r13, 32,88,144,200,256, 152, 120,176, OFF_fA(%rsp)
    FLATTEN %r13, 88,144,200,256,312, 208, 176,232, OFF_fB(%rsp)

    /* ---- reconstruction at cell A (-> VL) ---- */
    movsd   OFF_fA(%rsp), %xmm15
    RECON   %r13, 0,  0,56,112,168,224, %xmm15, OFF_VL+0(%rsp),  OFF_scratch(%rsp)
    RECON   %r13, 8,  0,56,112,168,224, %xmm15, OFF_VL+8(%rsp),  OFF_scratch(%rsp)
    RECON   %r13, 16, 0,56,112,168,224, %xmm15, OFF_VL+16(%rsp), OFF_scratch(%rsp)
    RECON   %r13, 24, 0,56,112,168,224, %xmm15, OFF_VL+24(%rsp), OFF_scratch(%rsp)
    RECON   %r13, 32, 0,56,112,168,224, %xmm15, OFF_VL+32(%rsp), OFF_scratch(%rsp)
    RECON   %r13, 40, 0,56,112,168,224, %xmm15, OFF_VL+40(%rsp), OFF_scratch(%rsp)
    RECON   %r13, 48, 0,56,112,168,224, %xmm15, OFF_VL+48(%rsp), OFF_scratch(%rsp)

    /* ---- reconstruction at cell B (-> VR) ---- */
    movsd   OFF_fB(%rsp), %xmm15
    RECON   %r13, 0,  56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+0(%rsp)
    RECON   %r13, 8,  56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+8(%rsp)
    RECON   %r13, 16, 56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+16(%rsp)
    RECON   %r13, 24, 56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+24(%rsp)
    RECON   %r13, 32, 56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+32(%rsp)
    RECON   %r13, 40, 56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+40(%rsp)
    RECON   %r13, 48, 56,112,168,224,280, %xmm15, OFF_scratch(%rsp), OFF_VR+48(%rsp)

    /* ---- clamp rho,p ---- */
    movsd   OFF_smalldens(%rsp), %xmm0
    movsd   OFF_VL(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_VL(%rsp)

    movsd   OFF_smallpres(%rsp), %xmm0
    movsd   OFF_VL+32(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_VL+32(%rsp)

    movsd   OFF_smalldens(%rsp), %xmm0
    movsd   OFF_VR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_VR(%rsp)

    movsd   OFF_smallpres(%rsp), %xmm0
    movsd   OFF_VR+32(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_VR+32(%rsp)

    /* ---- H and hybrid&&H ---- */
    mov     (%r14), %rax
    or      8(%r14), %rax
    mov     %rax, %r9
    and     %r12, %r9

    /* ---- tiny check -> zero flux ---- */
    movsd   OFF_VL(%rsp), %xmm0
    comisd  OFF_tiny(%rsp), %xmm0
    jb      zero_flux
    movsd   OFF_VL+32(%rsp), %xmm0
    comisd  OFF_tiny(%rsp), %xmm0
    jb      zero_flux
    movsd   OFF_VR(%rsp), %xmm0
    comisd  OFF_tiny(%rsp), %xmm0
    jb      zero_flux
    movsd   OFF_VR+32(%rsp), %xmm0
    comisd  OFF_tiny(%rsp), %xmm0
    jb      zero_flux

    /* ---- cL, cR ---- */
    movsd   OFF_VL+40(%rsp), %xmm0
    mulsd   OFF_VL+32(%rsp), %xmm0
    divsd   OFF_VL(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_cL(%rsp)

    movsd   OFF_VR+40(%rsp), %xmm0
    mulsd   OFF_VR+32(%rsp), %xmm0
    divsd   OFF_VR(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_cR(%rsp)

    /* ---- SL, SR ---- */
    movsd   OFF_VL+8(%rsp), %xmm0
    subsd   OFF_cL(%rsp), %xmm0
    movsd   OFF_VR+8(%rsp), %xmm1
    subsd   OFF_cR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_SL(%rsp)

    movsd   OFF_VL+8(%rsp), %xmm0
    addsd   OFF_cL(%rsp), %xmm0
    movsd   OFF_VR+8(%rsp), %xmm1
    addsd   OFF_cR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_SR(%rsp)

    /* ---- EL, ER ---- */
    movsd   OFF_VL+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   OFF_VL+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   OFF_VL+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   OFF_VL(%rsp), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   OFF_VL+48(%rsp), %xmm0
    movsd   %xmm0, OFF_EL(%rsp)

    movsd   OFF_VR+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   OFF_VR+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   OFF_VR+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   OFF_VR(%rsp), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   OFF_VR+48(%rsp), %xmm0
    movsd   %xmm0, OFF_ER(%rsp)

    /* ---- FL ---- */
    movsd   OFF_VL(%rsp), %xmm0
    mulsd   OFF_VL+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FL(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VL+8(%rsp), %xmm1
    addsd   OFF_VL+32(%rsp), %xmm1
    movsd   %xmm1, OFF_FL+8(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VL+16(%rsp), %xmm1
    movsd   %xmm1, OFF_FL+16(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VL+24(%rsp), %xmm1
    movsd   %xmm1, OFF_FL+24(%rsp)
    movsd   OFF_EL(%rsp), %xmm1
    addsd   OFF_VL+32(%rsp), %xmm1
    mulsd   OFF_VL+8(%rsp), %xmm1
    movsd   %xmm1, OFF_FL+32(%rsp)

    /* ---- FR ---- */
    movsd   OFF_VR(%rsp), %xmm0
    mulsd   OFF_VR+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FR(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VR+8(%rsp), %xmm1
    addsd   OFF_VR+32(%rsp), %xmm1
    movsd   %xmm1, OFF_FR+8(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VR+16(%rsp), %xmm1
    movsd   %xmm1, OFF_FR+16(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_VR+24(%rsp), %xmm1
    movsd   %xmm1, OFF_FR+24(%rsp)
    movsd   OFF_ER(%rsp), %xmm1
    addsd   OFF_VR+32(%rsp), %xmm1
    mulsd   OFF_VR+8(%rsp), %xmm1
    movsd   %xmm1, OFF_FR+32(%rsp)

    /* ---- UL, UR ---- */
    movsd   OFF_VL(%rsp), %xmm0
    movsd   %xmm0, OFF_UL(%rsp)
    movsd   OFF_FL(%rsp), %xmm0
    movsd   %xmm0, OFF_UL+8(%rsp)
    movsd   OFF_VL(%rsp), %xmm0
    mulsd   OFF_VL+16(%rsp), %xmm0
    movsd   %xmm0, OFF_UL+16(%rsp)
    movsd   OFF_VL(%rsp), %xmm0
    mulsd   OFF_VL+24(%rsp), %xmm0
    movsd   %xmm0, OFF_UL+24(%rsp)
    movsd   OFF_EL(%rsp), %xmm0
    movsd   %xmm0, OFF_UL+32(%rsp)

    movsd   OFF_VR(%rsp), %xmm0
    movsd   %xmm0, OFF_UR(%rsp)
    movsd   OFF_FR(%rsp), %xmm0
    movsd   %xmm0, OFF_UR+8(%rsp)
    movsd   OFF_VR(%rsp), %xmm0
    mulsd   OFF_VR+16(%rsp), %xmm0
    movsd   %xmm0, OFF_UR+16(%rsp)
    movsd   OFF_VR(%rsp), %xmm0
    mulsd   OFF_VR+24(%rsp), %xmm0
    movsd   %xmm0, OFF_UR+24(%rsp)
    movsd   OFF_ER(%rsp), %xmm0
    movsd   %xmm0, OFF_UR+32(%rsp)

    /* ---- NL, NR ---- */
    movsd   OFF_SL(%rsp), %xmm0
    subsd   OFF_VL+8(%rsp), %xmm0
    movsd   %xmm0, OFF_NL(%rsp)
    movsd   OFF_SR(%rsp), %xmm0
    subsd   OFF_VR+8(%rsp), %xmm0
    movsd   %xmm0, OFF_NR(%rsp)

    /* ---- qstar ---- */
    movsd   OFF_VR(%rsp), %xmm0
    mulsd   OFF_VR+8(%rsp), %xmm0
    mulsd   OFF_NR(%rsp), %xmm0
    movsd   OFF_VL(%rsp), %xmm1
    mulsd   OFF_VL+8(%rsp), %xmm1
    mulsd   OFF_NL(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   OFF_VL+32(%rsp), %xmm0
    subsd   OFF_VR+32(%rsp), %xmm0

    movsd   OFF_VR(%rsp), %xmm1
    mulsd   OFF_NR(%rsp), %xmm1
    movsd   OFF_VL(%rsp), %xmm2
    mulsd   OFF_NL(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_qstar(%rsp)

    /* ---- DL, DR ---- */
    movsd   OFF_SL(%rsp), %xmm0
    subsd   OFF_qstar(%rsp), %xmm0
    movsd   %xmm0, OFF_DL(%rsp)
    movsd   OFF_SR(%rsp), %xmm0
    subsd   OFF_qstar(%rsp), %xmm0
    movsd   %xmm0, OFF_DR(%rsp)

    /* ---- pstar ---- */
    movsd   OFF_qstar(%rsp), %xmm0
    subsd   OFF_VL+8(%rsp), %xmm0
    mulsd   OFF_NL(%rsp), %xmm0
    mulsd   OFF_VL(%rsp), %xmm0
    addsd   OFF_VL+32(%rsp), %xmm0
    movsd   %xmm0, OFF_pstar(%rsp)

    /* ---- UstarL ---- */
    movsd   OFF_VL(%rsp), %xmm0
    mulsd   OFF_NL(%rsp), %xmm0
    divsd   OFF_DL(%rsp), %xmm0
    movsd   %xmm0, OFF_UstarL(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_qstar(%rsp), %xmm1
    movsd   %xmm1, OFF_UstarL+8(%rsp)
    movsd   OFF_VL+16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_UstarL+16(%rsp)
    movsd   OFF_VL+24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_UstarL+24(%rsp)
    movsd   OFF_EL(%rsp), %xmm1
    mulsd   OFF_NL(%rsp), %xmm1
    movsd   OFF_pstar(%rsp), %xmm2
    mulsd   OFF_qstar(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   OFF_VL+32(%rsp), %xmm2
    mulsd   OFF_VL+8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   OFF_DL(%rsp), %xmm1
    movsd   %xmm1, OFF_UstarL+32(%rsp)

    /* ---- UstarR ---- */
    movsd   OFF_VR(%rsp), %xmm0
    mulsd   OFF_NR(%rsp), %xmm0
    divsd   OFF_DR(%rsp), %xmm0
    movsd   %xmm0, OFF_UstarR(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   OFF_qstar(%rsp), %xmm1
    movsd   %xmm1, OFF_UstarR+8(%rsp)
    movsd   OFF_VR+16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_UstarR+16(%rsp)
    movsd   OFF_VR+24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_UstarR+24(%rsp)
    movsd   OFF_ER(%rsp), %xmm1
    mulsd   OFF_NR(%rsp), %xmm1
    movsd   OFF_pstar(%rsp), %xmm2
    mulsd   OFF_qstar(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   OFF_VR+32(%rsp), %xmm2
    mulsd   OFF_VR+8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   OFF_DR(%rsp), %xmm1
    movsd   %xmm1, OFF_UstarR+32(%rsp)

    /* ---- branch selection ---- */
    test    %r9, %r9
    jnz     hllc_branch

    movsd   OFF_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     case_FL

    movsd   OFF_qstar(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     case_FLstar

    movsd   OFF_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     case_FRstar

    jmp     case_FR

hllc_branch:
    movsd   OFF_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      case_FL

    movsd   OFF_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      case_FR

    jmp     case_hllc_mid

case_FL:
    movsd   OFF_FL(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)
    movsd   OFF_FL+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+8(%rsp)
    movsd   OFF_FL+16(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+16(%rsp)
    movsd   OFF_FL+24(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+24(%rsp)
    movsd   OFF_FL+32(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+32(%rsp)
    jmp     after_flux

case_FR:
    movsd   OFF_FR(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)
    movsd   OFF_FR+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+8(%rsp)
    movsd   OFF_FR+16(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+16(%rsp)
    movsd   OFF_FR+24(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+24(%rsp)
    movsd   OFF_FR+32(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+32(%rsp)
    jmp     after_flux

case_FLstar:
    movsd   OFF_SL(%rsp), %xmm5
    movsd   OFF_UstarL(%rsp), %xmm0
    subsd   OFF_UL(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FL(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)

    movsd   OFF_UstarL+8(%rsp), %xmm0
    subsd   OFF_UL+8(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FL+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+8(%rsp)

    movsd   OFF_UstarL+16(%rsp), %xmm0
    subsd   OFF_UL+16(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FL+16(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+16(%rsp)

    movsd   OFF_UstarL+24(%rsp), %xmm0
    subsd   OFF_UL+24(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FL+24(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+24(%rsp)

    movsd   OFF_UstarL+32(%rsp), %xmm0
    subsd   OFF_UL+32(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FL+32(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+32(%rsp)
    jmp     after_flux

case_FRstar:
    movsd   OFF_SR(%rsp), %xmm5
    movsd   OFF_UstarR(%rsp), %xmm0
    subsd   OFF_UR(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FR(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)

    movsd   OFF_UstarR+8(%rsp), %xmm0
    subsd   OFF_UR+8(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FR+8(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+8(%rsp)

    movsd   OFF_UstarR+16(%rsp), %xmm0
    subsd   OFF_UR+16(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FR+16(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+16(%rsp)

    movsd   OFF_UstarR+24(%rsp), %xmm0
    subsd   OFF_UR+24(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FR+24(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+24(%rsp)

    movsd   OFF_UstarR+32(%rsp), %xmm0
    subsd   OFF_UR+32(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   OFF_FR+32(%rsp), %xmm0
    movsd   %xmm0, OFF_FluxR+32(%rsp)
    jmp     after_flux

case_hllc_mid:
    movsd   OFF_SR(%rsp), %xmm5
    movsd   OFF_SL(%rsp), %xmm6
    movsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm7
    movsd   %xmm5, %xmm8
    subsd   %xmm6, %xmm8

    movsd   OFF_FL(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   OFF_FR(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR(%rsp), %xmm1
    subsd   OFF_UL(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)

    movsd   OFF_FL+8(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   OFF_FR+8(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR+8(%rsp), %xmm1
    subsd   OFF_UL+8(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, OFF_FluxR+8(%rsp)

    movsd   OFF_FL+16(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   OFF_FR+16(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR+16(%rsp), %xmm1
    subsd   OFF_UL+16(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, OFF_FluxR+16(%rsp)

    movsd   OFF_FL+24(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   OFF_FR+24(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR+24(%rsp), %xmm1
    subsd   OFF_UL+24(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, OFF_FluxR+24(%rsp)

    movsd   OFF_FL+32(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   OFF_FR+32(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR+32(%rsp), %xmm1
    subsd   OFF_UL+32(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, OFF_FluxR+32(%rsp)
    jmp     after_flux

zero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, OFF_FluxR(%rsp)
    movsd   %xmm0, OFF_FluxR+8(%rsp)
    movsd   %xmm0, OFF_FluxR+16(%rsp)
    movsd   %xmm0, OFF_FluxR+24(%rsp)
    movsd   %xmm0, OFF_FluxR+32(%rsp)

after_flux:
    /* ---- artificial viscosity ---- */
    movsd   120(%r13), %xmm0      /* uA */
    movsd   176(%r13), %xmm1      /* uB */
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    mulsd   OFF_cvisc(%rsp), %xmm0
    movsd   %xmm0, %xmm9           /* nu */

    movsd   120(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   128(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   112(%r13), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   160(%r13), %xmm0
    movsd   %xmm0, %xmm10          /* EvA */

    movsd   176(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   184(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   192(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   168(%r13), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   216(%r13), %xmm0
    movsd   %xmm0, %xmm11          /* EvB */

    movsd   112(%r13), %xmm0
    subsd   168(%r13), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   OFF_FluxR(%rsp), %xmm0
    movsd   %xmm0, (%r15)

    movsd   112(%r13), %xmm0
    mulsd   120(%r13), %xmm0
    movsd   168(%r13), %xmm1
    mulsd   176(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   OFF_FluxR+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   112(%r13), %xmm0
    mulsd   128(%r13), %xmm0
    movsd   168(%r13), %xmm1
    mulsd   184(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   OFF_FluxR+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   112(%r13), %xmm0
    mulsd   136(%r13), %xmm0
    movsd   168(%r13), %xmm1
    mulsd   192(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   OFF_FluxR+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   %xmm10, %xmm0
    subsd   %xmm11, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   OFF_FluxR+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)

    add     $56, %r13
    add     $8, %r14
    add     $40, %r15
    dec     %r11
    jnz     loop_start

    add     $FRAME_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size ni_faceflux, . - ni_faceflux
