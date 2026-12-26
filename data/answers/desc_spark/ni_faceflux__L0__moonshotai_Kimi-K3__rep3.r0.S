```asm
    .set L_TINY,      0
    .set L_SDENS,     8
    .set L_SPRES,     16
    .set L_CVC,       24
    .set L_PREVP,     32
    .set L_QM,        96
    .set L_QP,        160
    .set L_UL,        224
    .set L_UR,        272
    .set L_FL,        320
    .set L_FR,        368
    .set L_US,        416
    .set L_F,         464
    .set L_A,         472
    .set L_CP,        480
    .set L_B1,        528
    .set L_B2,        536
    .set L_B3,        544
    .set L_SL,        552
    .set L_SR,        560
    .set L_CONTACT,   568
    .set L_PSTAR,     576
    .set L_NU,        584
    .set L_HLL,       592
    .set L_LM,        600
    .set L_RM,        608

    .macro CONS_STACK qb, ub
    vmovsd \qb+0(%rsp), %xmm0
    vmovsd %xmm0, \ub+0(%rsp)

    vmovsd \qb+8(%rsp), %xmm0
    vmulsd \qb+0(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, \ub+8(%rsp)

    vmovsd \qb+16(%rsp), %xmm0
    vmulsd \qb+0(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, \ub+16(%rsp)

    vmovsd \qb+24(%rsp), %xmm0
    vmulsd \qb+0(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, \ub+24(%rsp)

    vmovsd \qb+8(%rsp), %xmm0
    vmulsd \qb+8(%rsp), %xmm0, %xmm0
    vmovsd \qb+16(%rsp), %xmm1
    vmulsd \qb+16(%rsp), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd \qb+24(%rsp), %xmm1
    vmulsd \qb+24(%rsp), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd C_HALF(%rip), %xmm3
    vmulsd \qb+0(%rsp), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd \qb+48(%rsp), %xmm3, %xmm3
    vmovsd %xmm3, \ub+32(%rsp)
    .endm

    .macro CONS_REG qr, ub
    vmovsd 0(\qr), %xmm0
    vmovsd %xmm0, \ub+0(%rsp)

    vmovsd 8(\qr), %xmm0
    vmulsd 0(\qr), %xmm0, %xmm0
    vmovsd %xmm0, \ub+8(%rsp)

    vmovsd 16(\qr), %xmm0
    vmulsd 0(\qr), %xmm0, %xmm0
    vmovsd %xmm0, \ub+16(%rsp)

    vmovsd 24(\qr), %xmm0
    vmulsd 0(\qr), %xmm0, %xmm0
    vmovsd %xmm0, \ub+24(%rsp)

    vmovsd 8(\qr), %xmm0
    vmulsd 8(\qr), %xmm0, %xmm0
    vmovsd 16(\qr), %xmm1
    vmulsd 16(\qr), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 24(\qr), %xmm1
    vmulsd 24(\qr), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd C_HALF(%rip), %xmm3
    vmulsd 0(\qr), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd 48(\qr), %xmm3, %xmm3
    vmovsd %xmm3, \ub+32(%rsp)
    .endm

    .macro PHYS_STACK qb, ub, fb
    vmovsd \qb+8(%rsp), %xmm7

    vmovsd \ub+0(%rsp), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, \fb+0(%rsp)

    vmovsd \ub+8(%rsp), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vaddsd \qb+32(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, \fb+8(%rsp)

    vmovsd \ub+16(%rsp), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, \fb+16(%rsp)

    vmovsd \ub+24(%rsp), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, \fb+24(%rsp)

    vmovsd \ub+32(%rsp), %xmm0
    vaddsd \qb+32(%rsp), %xmm0, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, \fb+32(%rsp)
    .endm

    .macro STAR_STACK qb, ub, fb, bound
    vmovsd \bound(%rsp), %xmm0
    vmovsd \qb+8(%rsp), %xmm1
    vsubsd %xmm1, %xmm0, %xmm2
    vmovsd L_CONTACT(%rsp), %xmm3
    vsubsd %xmm3, %xmm0, %xmm4

    vmovsd \qb+0(%rsp), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, L_US+0(%rsp)

    vmovsd \ub+16(%rsp), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, L_US+16(%rsp)

    vmovsd \ub+24(%rsp), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, L_US+24(%rsp)

    vmovsd L_US+0(%rsp), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, L_US+8(%rsp)

    vmovsd \ub+32(%rsp), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vmovsd L_PSTAR(%rsp), %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd \qb+32(%rsp), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, L_US+32(%rsp)

    vmovsd \fb+0(%rsp), %xmm0
    vmovsd L_US+0(%rsp), %xmm1
    vsubsd \ub+0(%rsp), %xmm1, %xmm1
    vmovsd \bound(%rsp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r14)

    vmovsd \fb+8(%rsp), %xmm0
    vmovsd L_US+8(%rsp), %xmm1
    vsubsd \ub+8(%rsp), %xmm1, %xmm1
    vmovsd \bound(%rsp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 8(%r14)

    vmovsd \fb+16(%rsp), %xmm0
    vmovsd L_US+16(%rsp), %xmm1
    vsubsd \ub+16(%rsp), %xmm1, %xmm1
    vmovsd \bound(%rsp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 16(%r14)

    vmovsd \fb+24(%rsp), %xmm0
    vmovsd L_US+24(%rsp), %xmm1
    vsubsd \ub+24(%rsp), %xmm1, %xmm1
    vmovsd \bound(%rsp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 24(%r14)

    vmovsd \fb+32(%rsp), %xmm0
    vmovsd L_US+32(%rsp), %xmm1
    vsubsd \ub+32(%rsp), %xmm1, %xmm1
    vmovsd \bound(%rsp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 32(%r14)
    .endm


    .section .rodata
    .p2align 3
C_ZERO:       .double 0.0
C_ONE:        .double 1.0
C_TWO:        .double 2.0
C_THREE:      .double 3.0
C_FOUR:       .double 4.0
C_FIVE:       .double 5.0
C_SIX:        .double 6.0
C_SEVEN:      .double 7.0
C_ELEVEN:     .double 11.0
C_POINT1:     .double 0.10
C_QUARTER:    .double 0.25
C_POINT3:     .double 0.3
C_POINT6:     .double 0.6
C_HALF:       .double 0.5
C_POINT75:    .double 0.75
C_POINT85:    .double 0.85
C_SMALL99:    .double 1e-99
C_SMALL36:    .double 1e-36
C_13_12:      .quad 0x3ff1555555555555
C_ABS_MASK:   .quad 0x7fffffffffffffff


    .text
    .p2align 4
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
