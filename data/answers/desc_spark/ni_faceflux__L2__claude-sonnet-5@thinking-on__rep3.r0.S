/* ni_faceflux - x86-64 SysV AT&T syntax, SSE2 */

        .section .rodata
        .align 16
ABS_MASK:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
C_ONE:      .double 1.0
C_HALF:     .double 0.5
C_ETA:      .double 1e-99
C_085:      .double 0.85
C_075:      .double 0.75
C_TEN:      .double 10.0
C_TWO:      .double 2.0
C_1_3:      .double 0.3333333333333333
C_7_6:      .double 1.1666666666666667
C_11_6:     .double 1.8333333333333333
C_1_6:      .double 0.16666666666666666
C_5_6:      .double 0.8333333333333334
C_13_12:    .double 1.0833333333333333
C_1_4:      .double 0.25
C_THREE:    .double 3.0
C_FOUR:     .double 4.0
C_EPSBETA:  .double 1e-36
C_G_P1:     .double 0.1
C_G_P2:     .double 0.6
C_G_P3:     .double 0.3
C_G_M1:     .double 0.3
C_G_M2:     .double 0.6
C_G_M3:     .double 0.1

/* ---- stack frame offsets ---- */
.equ OFF_TINY,       0
.equ OFF_SMALLDENS,  8
.equ OFF_SMALLPRES, 16
.equ OFF_CVISC,     24
.equ OFF_FC_A,      32
.equ OFF_FC_B,      40
.equ OFF_VL,        48
.equ OFF_VR,        104
.equ OFF_UL,        160
.equ OFF_UR,        200
.equ OFF_FL,        240
.equ OFF_FR,        280
.equ OFF_USL,       320
.equ OFF_USR,       360
.equ OFF_FOUT,      400
.equ OFF_SL,        440
.equ OFF_SR,        448
.equ OFF_QSTAR,     456
.equ OFF_PSTAR,     464
.equ OFF_H,         472
.equ OFF_T0,        480
.equ OFF_T1,        488
.equ OFF_T2,        496
.equ OFF_T3,        504
.equ OFF_T4,        512
.equ OFF_T5,        520
.equ OFF_T6,        528
.equ OFF_T7,        536
.equ OFF_T8,        544
.equ OFF_T9,        552
.equ OFF_T10,       560
.equ OFF_T11,       568
.equ OFF_T12,       576
.equ OFF_T13,       584
.equ OFF_T14,       592
.equ OFF_T15,       600
.equ OFF_Q0,        608
.equ OFF_QP,        616
.equ OFF_QM,        624
.equ FRAME_SIZE,    640

/* ---------------- macros ---------------- */

.macro FLATTEN pC, outoff
    movsd  -56+32(\pC), %xmm0
    movsd  56+32(\pC), %xmm1
    movsd  %xmm1, %xmm2
    subsd  %xmm0, %xmm2
    andpd  ABS_MASK(%rip), %xmm2

    movsd  -112+32(\pC), %xmm3
    movsd  112+32(\pC), %xmm4
    movsd  %xmm4, %xmm5
    subsd  %xmm3, %xmm5
    andpd  ABS_MASK(%rip), %xmm5
    movsd  C_ETA(%rip), %xmm6
    maxsd  %xmm6, %xmm5

    movsd  %xmm2, %xmm6
    divsd  %xmm5, %xmm6

    movsd  32(\pC), %xmm7
    movsd  40(\pC), %xmm8
    mulsd  %xmm7, %xmm8
    movsd  %xmm2, %xmm9
    divsd  %xmm8, %xmm9

    movsd  C_085(%rip), %xmm10
    subsd  %xmm6, %xmm10
    mulsd  C_TEN(%rip), %xmm10
    xorpd  %xmm11, %xmm11
    maxsd  %xmm11, %xmm10
    movsd  C_ONE(%rip), %xmm11
    minsd  %xmm11, %xmm10

    movsd  C_075(%rip), %xmm11
    subsd  %xmm9, %xmm11
    mulsd  C_TWO(%rip), %xmm11
    xorpd  %xmm12, %xmm12
    maxsd  %xmm12, %xmm11
    movsd  C_ONE(%rip), %xmm12
    minsd  %xmm12, %xmm11

    movsd  %xmm10, %xmm12
    maxsd  %xmm11, %xmm12

    movsd  8(\pC), %xmm13
    movsd  56+8(\pC), %xmm14
    comisd %xmm13, %xmm14
    jb 1f
    movsd  C_ONE(%rip), %xmm12
1:
    movsd  %xmm12, \outoff(%rsp)
.endm

.macro RECON_VAR pC, voff, fCoff, keep, outoff
    movsd  -112+\voff(\pC), %xmm0
    movsd  -56+\voff(\pC), %xmm1
    movsd  \voff(\pC), %xmm2
    movsd  56+\voff(\pC), %xmm3
    movsd  112+\voff(\pC), %xmm4
    movsd  %xmm2, OFF_Q0(%rsp)

    movsd %xmm0, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_T0(%rsp)

    movsd %xmm1, %xmm5
    mulsd C_1_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd C_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, OFF_T1(%rsp)

    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, OFF_T2(%rsp)

    movsd %xmm0, %xmm5
    mulsd C_1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, OFF_T3(%rsp)

    movsd %xmm1, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, OFF_T4(%rsp)

    movsd %xmm2, %xmm5
    mulsd C_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_T5(%rsp)

    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd C_FOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd C_THREE(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_T6(%rsp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_T7(%rsp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_THREE(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd C_FOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_T8(%rsp)

    movsd OFF_T6(%rsp), %xmm5
    subsd OFF_T8(%rsp), %xmm5
    andpd ABS_MASK(%rip), %xmm5
    movsd %xmm5, OFF_T9(%rsp)

    movsd OFF_T6(%rsp), %xmm0
    addsd C_EPSBETA(%rip), %xmm0
    movsd OFF_T9(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd C_ONE(%rip), %xmm1
    movsd %xmm1, %xmm2
    mulsd C_G_P1(%rip), %xmm2
    movsd %xmm2, OFF_T10(%rsp)
    movsd %xmm1, %xmm2
    mulsd C_G_M1(%rip), %xmm2
    movsd %xmm2, OFF_T13(%rsp)

    movsd OFF_T7(%rsp), %xmm0
    addsd C_EPSBETA(%rip), %xmm0
    movsd OFF_T9(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd C_ONE(%rip), %xmm1
    movsd %xmm1, %xmm2
    mulsd C_G_P2(%rip), %xmm2
    movsd %xmm2, OFF_T11(%rsp)
    movsd %xmm1, %xmm2
    mulsd C_G_M2(%rip), %xmm2
    movsd %xmm2, OFF_T14(%rsp)

    movsd OFF_T8(%rsp), %xmm0
    addsd C_EPSBETA(%rip), %xmm0
    movsd OFF_T9(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd C_ONE(%rip), %xmm1
    movsd %xmm1, %xmm2
    mulsd C_G_P3(%rip), %xmm2
    movsd %xmm2, OFF_T12(%rsp)
    movsd %xmm1, %xmm2
    mulsd C_G_M3(%rip), %xmm2
    movsd %xmm2, OFF_T15(%rsp)

    movsd OFF_T10(%rsp), %xmm0
    addsd OFF_T11(%rsp), %xmm0
    addsd OFF_T12(%rsp), %xmm0
    movsd OFF_T10(%rsp), %xmm1
    mulsd OFF_T0(%rsp), %xmm1
    movsd OFF_T11(%rsp), %xmm2
    mulsd OFF_T1(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd OFF_T12(%rsp), %xmm2
    mulsd OFF_T2(%rsp), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm15

    movsd OFF_T13(%rsp), %xmm0
    addsd OFF_T14(%rsp), %xmm0
    addsd OFF_T15(%rsp), %xmm0
    movsd OFF_T13(%rsp), %xmm1
    mulsd OFF_T3(%rsp), %xmm1
    movsd OFF_T14(%rsp), %xmm2
    mulsd OFF_T4(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd OFF_T15(%rsp), %xmm2
    mulsd OFF_T5(%rsp), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm14

    movsd \fCoff(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    movsd C_ONE(%rip), %xmm2
    subsd %xmm0, %xmm2

    movsd %xmm15, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, OFF_QP(%rsp)

    movsd %xmm14, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, OFF_QM(%rsp)

    movsd OFF_QP(%rsp), %xmm0
    movsd OFF_Q0(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_Q0(%rsp), %xmm2
    movsd OFF_QM(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm0
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm0
    ja 1f
    movsd OFF_Q0(%rsp), %xmm0
    movsd %xmm0, OFF_QP(%rsp)
    movsd %xmm0, OFF_QM(%rsp)
1:
    .ifc \keep,PLUS
    movsd OFF_QP(%rsp), %xmm0
    .else
    movsd OFF_QM(%rsp), %xmm0
    .endif
    movsd %xmm0, \outoff(%rsp)
.endm

/* ---------------- function ---------------- */

        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
        push %rbp
        sub  $FRAME_SIZE, %rsp

        mov  %rdi, %r12
        mov  %rsi, %r13
        mov  %rdx, %r14
        mov  %rcx, %r15
        mov  %r8,  %rbx

        movsd %xmm0, OFF_TINY(%rsp)
        movsd %xmm1, OFF_SMALLDENS(%rsp)
        movsd %xmm2, OFF_SMALLPRES(%rsp)
        movsd %xmm3, OFF_CVISC(%rsp)

        xor %eax, %eax
.Lface_loop:
        cmp %r12, %rax
        jg .Lloop_done

        mov %rax, %r10
        add $3, %r10
        imul $56, %r10
        add %r13, %r10
        lea -56(%r10), %r11

        movq (%r14,%rax,8), %r8
        movq 8(%r14,%rax,8), %r9
        or %r9, %r8
        movq %r8, OFF_H(%rsp)

        FLATTEN %r11, OFF_FC_A
        FLATTEN %r10, OFF_FC_B

        .irp voff,0,8,16,24,32,40,48
        RECON_VAR %r11, \voff, OFF_FC_A, PLUS, OFF_VL+\voff
        .endr
        .irp voff,0,8,16,24,32,40,48
        RECON_VAR %r10, \voff, OFF_FC_B, MINUS, OFF_VR+\voff
        .endr

        movsd OFF_VL+0(%rsp), %xmm0
        maxsd OFF_SMALLDENS(%rsp), %xmm0
        movsd %xmm0, OFF_VL+0(%rsp)
        movsd OFF_VL+32(%rsp), %xmm0
        maxsd OFF_SMALLPRES(%rsp), %xmm0
        movsd %xmm0, OFF_VL+32(%rsp)
        movsd OFF_VR+0(%rsp), %xmm0
        maxsd OFF_SMALLDENS(%rsp), %xmm0
        movsd %xmm0, OFF_VR+0(%rsp)
        movsd OFF_VR+32(%rsp), %xmm0
        maxsd OFF_SMALLPRES(%rsp), %xmm0
        movsd %xmm0, OFF_VR+32(%rsp)

        movsd OFF_TINY(%rsp), %xmm0
        movsd OFF_VL+0(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jb .Lzero
        movsd OFF_VL+32(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jb .Lzero
        movsd OFF_VR+0(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jb .Lzero
        movsd OFF_VR+32(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jb .Lzero
        jmp .Lfull
.Lzero:
        xorpd %xmm0, %xmm0
        .irp k,0,8,16,24,32
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lfull:
        movsd OFF_VL+40(%rsp), %xmm0
        mulsd OFF_VL+32(%rsp), %xmm0
        divsd OFF_VL+0(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, OFF_T0(%rsp)

        movsd OFF_VR+40(%rsp), %xmm0
        mulsd OFF_VR+32(%rsp), %xmm0
        divsd OFF_VR+0(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, OFF_T1(%rsp)

        movsd OFF_VL+8(%rsp), %xmm0
        subsd OFF_T0(%rsp), %xmm0
        movsd OFF_VR+8(%rsp), %xmm1
        subsd OFF_T1(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, OFF_SL(%rsp)

        movsd OFF_VL+8(%rsp), %xmm0
        addsd OFF_T0(%rsp), %xmm0
        movsd OFF_VR+8(%rsp), %xmm1
        addsd OFF_T1(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, OFF_SR(%rsp)

        movsd OFF_VL+8(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        movsd OFF_VL+16(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_VL+24(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd OFF_VL+0(%rsp), %xmm0
        mulsd C_HALF(%rip), %xmm0
        addsd OFF_VL+48(%rsp), %xmm0
        movsd %xmm0, OFF_UL+32(%rsp)

        movsd OFF_VR+8(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        movsd OFF_VR+16(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_VR+24(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd OFF_VR+0(%rsp), %xmm0
        mulsd C_HALF(%rip), %xmm0
        addsd OFF_VR+48(%rsp), %xmm0
        movsd %xmm0, OFF_UR+32(%rsp)

        movsd OFF_VL+0(%rsp), %xmm0
        movsd %xmm0, OFF_UL+0(%rsp)
        movsd OFF_VL+8(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UL+8(%rsp)
        movsd OFF_VL+16(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UL+16(%rsp)
        movsd OFF_VL+24(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UL+24(%rsp)

        movsd OFF_VR+0(%rsp), %xmm0
        movsd %xmm0, OFF_UR+0(%rsp)
        movsd OFF_VR+8(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UR+8(%rsp)
        movsd OFF_VR+16(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UR+16(%rsp)
        movsd OFF_VR+24(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, OFF_UR+24(%rsp)

        movsd OFF_UL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FL+0(%rsp)
        movsd OFF_VL+8(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        addsd OFF_VL+32(%rsp), %xmm0
        movsd %xmm0, OFF_FL+8(%rsp)
        movsd OFF_UL+16(%rsp), %xmm0
        mulsd OFF_VL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FL+16(%rsp)
        movsd OFF_UL+24(%rsp), %xmm0
        mulsd OFF_VL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FL+24(%rsp)
        movsd OFF_UL+32(%rsp), %xmm0
        addsd OFF_VL+32(%rsp), %xmm0
        mulsd OFF_VL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FL+32(%rsp)

        movsd OFF_UR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FR+0(%rsp)
        movsd OFF_VR+8(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        addsd OFF_VR+32(%rsp), %xmm0
        movsd %xmm0, OFF_FR+8(%rsp)
        movsd OFF_UR+16(%rsp), %xmm0
        mulsd OFF_VR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FR+16(%rsp)
        movsd OFF_UR+24(%rsp), %xmm0
        mulsd OFF_VR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FR+24(%rsp)
        movsd OFF_UR+32(%rsp), %xmm0
        addsd OFF_VR+32(%rsp), %xmm0
        mulsd OFF_VR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FR+32(%rsp)

        movsd OFF_SR(%rsp), %xmm0
        subsd OFF_VR+8(%rsp), %xmm0
        mulsd OFF_UR+8(%rsp), %xmm0
        movsd %xmm0, OFF_T2(%rsp)

        movsd OFF_SL(%rsp), %xmm0
        subsd OFF_VL+8(%rsp), %xmm0
        mulsd OFF_UL+8(%rsp), %xmm0
        movsd %xmm0, OFF_T3(%rsp)

        movsd OFF_T2(%rsp), %xmm0
        subsd OFF_T3(%rsp), %xmm0
        addsd OFF_VL+32(%rsp), %xmm0
        subsd OFF_VR+32(%rsp), %xmm0
        movsd %xmm0, OFF_T4(%rsp)

        movsd OFF_SR(%rsp), %xmm0
        subsd OFF_VR+8(%rsp), %xmm0
        mulsd OFF_VR+0(%rsp), %xmm0
        movsd OFF_SL(%rsp), %xmm1
        subsd OFF_VL+8(%rsp), %xmm1
        mulsd OFF_VL+0(%rsp), %xmm1
        subsd %xmm1, %xmm0
        movsd %xmm0, OFF_T5(%rsp)

        movsd OFF_T4(%rsp), %xmm0
        divsd OFF_T5(%rsp), %xmm0
        movsd %xmm0, OFF_QSTAR(%rsp)

        movsd OFF_SL(%rsp), %xmm0
        subsd OFF_VL+8(%rsp), %xmm0
        movsd %xmm0, OFF_T6(%rsp)

        movsd OFF_SR(%rsp), %xmm0
        subsd OFF_VR+8(%rsp), %xmm0
        movsd %xmm0, OFF_T7(%rsp)

        movsd OFF_SL(%rsp), %xmm0
        subsd OFF_QSTAR(%rsp), %xmm0
        movsd %xmm0, OFF_T8(%rsp)

        movsd OFF_SR(%rsp), %xmm0
        subsd OFF_QSTAR(%rsp), %xmm0
        movsd %xmm0, OFF_T9(%rsp)

        movsd OFF_QSTAR(%rsp), %xmm0
        subsd OFF_VL+8(%rsp), %xmm0
        mulsd OFF_T6(%rsp), %xmm0
        mulsd OFF_VL+0(%rsp), %xmm0
        addsd OFF_VL+32(%rsp), %xmm0
        movsd %xmm0, OFF_PSTAR(%rsp)

        movsd OFF_VL+0(%rsp), %xmm0
        mulsd OFF_T6(%rsp), %xmm0
        divsd OFF_T8(%rsp), %xmm0
        movsd %xmm0, OFF_USL+0(%rsp)
        movsd %xmm0, OFF_T10(%rsp)

        movsd OFF_T10(%rsp), %xmm0
        mulsd OFF_QSTAR(%rsp), %xmm0
        movsd %xmm0, OFF_USL+8(%rsp)

        movsd OFF_VL+0(%rsp), %xmm0
        mulsd OFF_VL+16(%rsp), %xmm0
        mulsd OFF_T6(%rsp), %xmm0
        divsd OFF_T8(%rsp), %xmm0
        movsd %xmm0, OFF_USL+16(%rsp)

        movsd OFF_VL+0(%rsp), %xmm0
        mulsd OFF_VL+24(%rsp), %xmm0
        mulsd OFF_T6(%rsp), %xmm0
        divsd OFF_T8(%rsp), %xmm0
        movsd %xmm0, OFF_USL+24(%rsp)

        movsd OFF_UL+32(%rsp), %xmm0
        mulsd OFF_T6(%rsp), %xmm0
        movsd OFF_PSTAR(%rsp), %xmm1
        mulsd OFF_QSTAR(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_VL+32(%rsp), %xmm1
        mulsd OFF_VL+8(%rsp), %xmm1
        subsd %xmm1, %xmm0
        divsd OFF_T8(%rsp), %xmm0
        movsd %xmm0, OFF_USL+32(%rsp)

        movsd OFF_VR+0(%rsp), %xmm0
        mulsd OFF_T7(%rsp), %xmm0
        divsd OFF_T9(%rsp), %xmm0
        movsd %xmm0, OFF_USR+0(%rsp)
        movsd %xmm0, OFF_T11(%rsp)

        movsd OFF_T11(%rsp), %xmm0
        mulsd OFF_QSTAR(%rsp), %xmm0
        movsd %xmm0, OFF_USR+8(%rsp)

        movsd OFF_VR+0(%rsp), %xmm0
        mulsd OFF_VR+16(%rsp), %xmm0
        mulsd OFF_T7(%rsp), %xmm0
        divsd OFF_T9(%rsp), %xmm0
        movsd %xmm0, OFF_USR+16(%rsp)

        movsd OFF_VR+0(%rsp), %xmm0
        mulsd OFF_VR+24(%rsp), %xmm0
        mulsd OFF_T7(%rsp), %xmm0
        divsd OFF_T9(%rsp), %xmm0
        movsd %xmm0, OFF_USR+24(%rsp)

        movsd OFF_UR+32(%rsp), %xmm0
        mulsd OFF_T7(%rsp), %xmm0
        movsd OFF_PSTAR(%rsp), %xmm1
        mulsd OFF_QSTAR(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_VR+32(%rsp), %xmm1
        mulsd OFF_VR+8(%rsp), %xmm1
        subsd %xmm1, %xmm0
        divsd OFF_T9(%rsp), %xmm0
        movsd %xmm0, OFF_USR+32(%rsp)

        cmpq $0, %r15
        je .Luse_normal
        cmpq $0, OFF_H(%rsp)
        je .Luse_normal
        jmp .Luse_hybrid

.Luse_normal:
        xorpd %xmm0, %xmm0
        movsd OFF_SL(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jae .Lnorm_FL
        movsd OFF_QSTAR(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jae .Lnorm_starL
        movsd OFF_SR(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jae .Lnorm_starR
        jmp .Lnorm_FR
.Lnorm_FL:
        .irp k,0,8,16,24,32
        movsd OFF_FL+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lnorm_starL:
        movsd OFF_SL(%rsp), %xmm5
        .irp k,0,8,16,24,32
        movsd OFF_USL+\k(%rsp), %xmm0
        subsd OFF_UL+\k(%rsp), %xmm0
        mulsd %xmm5, %xmm0
        addsd OFF_FL+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lnorm_starR:
        movsd OFF_SR(%rsp), %xmm5
        .irp k,0,8,16,24,32
        movsd OFF_USR+\k(%rsp), %xmm0
        subsd OFF_UR+\k(%rsp), %xmm0
        mulsd %xmm5, %xmm0
        addsd OFF_FR+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lnorm_FR:
        .irp k,0,8,16,24,32
        movsd OFF_FR+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done

.Luse_hybrid:
        xorpd %xmm0, %xmm0
        movsd OFF_SL(%rsp), %xmm1
        comisd %xmm0, %xmm1
        ja .Lhyb_FL
        movsd OFF_SR(%rsp), %xmm1
        comisd %xmm0, %xmm1
        jb .Lhyb_FR
        movsd OFF_SR(%rsp), %xmm6
        movsd OFF_SL(%rsp), %xmm7
        movsd %xmm6, %xmm8
        subsd %xmm7, %xmm8
        movsd %xmm8, OFF_T0(%rsp)
        .irp k,0,8,16,24,32
        movsd OFF_FL+\k(%rsp), %xmm0
        mulsd %xmm6, %xmm0
        movsd OFF_FR+\k(%rsp), %xmm1
        mulsd %xmm7, %xmm1
        subsd %xmm1, %xmm0
        movsd OFF_UR+\k(%rsp), %xmm2
        subsd OFF_UL+\k(%rsp), %xmm2
        movsd %xmm6, %xmm3
        mulsd %xmm7, %xmm3
        mulsd %xmm3, %xmm2
        addsd %xmm2, %xmm0
        divsd OFF_T0(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lhyb_FL:
        .irp k,0,8,16,24,32
        movsd OFF_FL+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr
        jmp .Lriemann_done
.Lhyb_FR:
        .irp k,0,8,16,24,32
        movsd OFF_FR+\k(%rsp), %xmm0
        movsd %xmm0, OFF_FOUT+\k(%rsp)
        .endr

.Lriemann_done:
        movsd 8(%r11), %xmm0
        movsd 8(%r10), %xmm1
        subsd %xmm1, %xmm0
        xorpd %xmm2, %xmm2
        maxsd %xmm2, %xmm0
        mulsd OFF_CVISC(%rsp), %xmm0
        movsd %xmm0, OFF_T0(%rsp)

        movsd 8(%r11), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd 0(%r11), %xmm0
        mulsd C_HALF(%rip), %xmm0
        addsd 48(%r11), %xmm0
        movsd %xmm0, OFF_T1(%rsp)

        movsd 8(%r10), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%r10), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%r10), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd 0(%r10), %xmm0
        mulsd C_HALF(%rip), %xmm0
        addsd 48(%r10), %xmm0
        movsd %xmm0, OFF_T2(%rsp)

        mov %rax, %r9
        imul $40, %r9
        add %rbx, %r9

        movsd 0(%r11), %xmm0
        subsd 0(%r10), %xmm0
        mulsd OFF_T0(%rsp), %xmm0
        addsd OFF_FOUT+0(%rsp), %xmm0
        movsd %xmm0, 0(%r9)

        movsd 0(%r11), %xmm0
        mulsd 8(%r11), %xmm0
        movsd 0(%r10), %xmm1
        mulsd 8(%r10), %xmm1
        subsd %xmm1, %xmm0
        mulsd OFF_T0(%rsp), %xmm0
        addsd OFF_FOUT+8(%rsp), %xmm0
        movsd %xmm0, 8(%r9)

        movsd 0(%r11), %xmm0
        mulsd 16(%r11), %xmm0
        movsd 0(%r10), %xmm1
        mulsd 16(%r10), %xmm1
        subsd %xmm1, %xmm0
        mulsd OFF_T0(%rsp), %xmm0
        addsd OFF_FOUT+16(%rsp), %xmm0
        movsd %xmm0, 16(%r9)

        movsd 0(%r11), %xmm0
        mulsd 24(%r11), %xmm0
        movsd 0(%r10), %xmm1
        mulsd 24(%r10), %xmm1
        subsd %xmm1, %xmm0
        mulsd OFF_T0(%rsp), %xmm0
        addsd OFF_FOUT+24(%rsp), %xmm0
        movsd %xmm0, 24(%r9)

        movsd OFF_T1(%rsp), %xmm0
        subsd OFF_T2(%rsp), %xmm0
        mulsd OFF_T0(%rsp), %xmm0
        addsd OFF_FOUT+32(%rsp), %xmm0
        movsd %xmm0, 32(%r9)

        inc %rax
        jmp .Lface_loop

.Lloop_done:
        add $FRAME_SIZE, %rsp
        pop %rbp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        ret
        .size ni_faceflux, .-ni_faceflux
