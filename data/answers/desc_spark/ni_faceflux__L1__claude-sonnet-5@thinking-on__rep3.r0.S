/* ni_faceflux: x86-64 AT&T syntax, SSE2 only.
 * SysV AMD64 calling convention:
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc,
 *   r8  = flux
 */

        .section .rodata
        .align 16
abs_mask:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff
sign_mask:      .quad 0x8000000000000000, 0x8000000000000000
        .align 8
c_1e_99:        .double 1e-99
c_0_85:         .double 0.85
c_0_10:         .double 0.10
c_1:            .double 1.0
c_0_75:         .double 0.75
c_0_50:         .double 0.50
c_2:            .double 2.0
c_5:            .double 5.0
c_7:            .double 7.0
c_11:           .double 11.0
c_6:            .double 6.0
c_13_12:        .double 1.0833333333333333
c_0_25:         .double 0.25
c_4:            .double 4.0
c_3:            .double 3.0
c_1e_36:        .double 1e-36
c_0_1:          .double 0.1
c_0_6:          .double 0.6
c_0_3:          .double 0.3
c_half:         .double 0.5

        /* stack-frame offsets relative to %rbp (after push rbp + push r12..r15) */
        .equ OFF_N,         -48
        .equ OFF_HYBRID,    -56
        .equ OFF_TINY,      -64
        .equ OFF_SMALLDENS, -72
        .equ OFF_SMALLPRES, -80
        .equ OFF_CVISC,     -88
        .equ OFF_Q,         -96
        .equ OFF_SHOCK,     -104
        .equ OFF_FLUX,      -112
        .equ OFF_LEFTBUF,   -120
        .equ OFF_RIGHTBUF,  -128
        .equ OFF_M,         -136
        .equ OFF_FLAT,      -144

        .equ OFF_F0, -184
        .equ OFF_F1, OFF_F0+8
        .equ OFF_F2, OFF_F0+16
        .equ OFF_F3, OFF_F0+24
        .equ OFF_F4, OFF_F0+32

        .equ OFF_UL0, -224
        .equ OFF_UL1, OFF_UL0+8
        .equ OFF_UL2, OFF_UL0+16
        .equ OFF_UL3, OFF_UL0+24
        .equ OFF_UL4, OFF_UL0+32

        .equ OFF_UR0, -264
        .equ OFF_UR1, OFF_UR0+8
        .equ OFF_UR2, OFF_UR0+16
        .equ OFF_UR3, OFF_UR0+24
        .equ OFF_UR4, OFF_UR0+32

        .equ OFF_FL0, -304
        .equ OFF_FL1, OFF_FL0+8
        .equ OFF_FL2, OFF_FL0+16
        .equ OFF_FL3, OFF_FL0+24
        .equ OFF_FL4, OFF_FL0+32

        .equ OFF_FR0, -344
        .equ OFF_FR1, OFF_FR0+8
        .equ OFF_FR2, OFF_FR0+16
        .equ OFF_FR3, OFF_FR0+24
        .equ OFF_FR4, OFF_FR0+32

        .equ OFF_SL, -352
        .equ OFF_SR, -360
        .equ OFF_LM, -368
        .equ OFF_RM, -376
        .equ OFF_QS, -384
        .equ OFF_PS, -392
        .equ OFF_S,  -400
        .equ OFF_NK, -408
        .equ OFF_DK, -416

        .equ OFF_US0, -456
        .equ OFF_US1, OFF_US0+8
        .equ OFF_US2, OFF_US0+16
        .equ OFF_US3, OFF_US0+24
        .equ OFF_US4, OFF_US0+32

        .text
        .globl ni_faceflux
        .type ni_faceflux,@function
ni_faceflux:
        push    %rbp
        mov     %rsp, %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $480, %rsp

        mov     %rdi, OFF_N(%rbp)
        mov     %rcx, OFF_HYBRID(%rbp)
        movsd   %xmm0, OFF_TINY(%rbp)
        movsd   %xmm1, OFF_SMALLDENS(%rbp)
        movsd   %xmm2, OFF_SMALLPRES(%rbp)
        movsd   %xmm3, OFF_CVISC(%rbp)
        mov     %rsi, OFF_Q(%rbp)
        mov     %rdx, OFF_SHOCK(%rbp)
        mov     %r8,  OFF_FLUX(%rbp)

        mov     %rdi, %rax
        add     $2, %rax
        mov     %rax, OFF_M(%rbp)

        imul    $112, %rax, %rcx
        sub     %rcx, %rsp

        mov     %rsp, %rdx
        mov     %rdx, OFF_LEFTBUF(%rbp)
        mov     OFF_M(%rbp), %rax
        imul    $56, %rax, %r9
        add     %r9, %rdx
        mov     %rdx, OFF_RIGHTBUF(%rbp)

/* ---------------- Step 1 + 2 : flattening + WENO reconstruction ---------------- */
        mov     OFF_Q(%rbp), %rsi
        lea     112(%rsi), %r8
        mov     OFF_LEFTBUF(%rbp), %r9
        mov     OFF_RIGHTBUF(%rbp), %r10
        mov     OFF_M(%rbp), %rcx
        xor     %r11, %r11
.Lstep12_loop:
        cmp     %rcx, %r11
        jge     .Lstep12_done

        /* ---- flattening coefficient ---- */
        movsd   88(%r8), %xmm0
        subsd   -24(%r8), %xmm0
        andpd   abs_mask(%rip), %xmm0

        movsd   144(%r8), %xmm1
        subsd   -80(%r8), %xmm1
        andpd   abs_mask(%rip), %xmm1

        movsd   c_1e_99(%rip), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm0, %xmm3
        divsd   %xmm2, %xmm3

        movsd   40(%r8), %xmm4
        mulsd   32(%r8), %xmm4
        movsd   %xmm0, %xmm5
        divsd   %xmm4, %xmm5

        movsd   c_0_85(%rip), %xmm6
        subsd   %xmm3, %xmm6
        divsd   c_0_10(%rip), %xmm6
        movsd   c_1(%rip), %xmm7
        minsd   %xmm7, %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6

        movsd   64(%r8), %xmm8
        movsd   8(%r8), %xmm9
        comisd  %xmm9, %xmm8
        jae     .Lflat_one

        movsd   c_0_75(%rip), %xmm10
        subsd   %xmm5, %xmm10
        divsd   c_0_50(%rip), %xmm10
        movsd   c_1(%rip), %xmm11
        minsd   %xmm11, %xmm10
        maxsd   %xmm10, %xmm6
        movsd   c_1(%rip), %xmm11
        minsd   %xmm11, %xmm6
        movsd   %xmm6, OFF_FLAT(%rbp)
        jmp     .Lflat_done
.Lflat_one:
        movsd   c_1(%rip), %xmm6
        movsd   %xmm6, OFF_FLAT(%rbp)
.Lflat_done:

        /* ---- k loop: reconstruction for 7 variables ---- */
        xor     %r12, %r12
.Lk_loop:
        cmp     $7, %r12
        jge     .Lk_done
        mov     %r12, %rax
        shl     $3, %rax

        movsd   -112(%r8,%rax), %xmm0
        movsd   -56(%r8,%rax), %xmm1
        movsd   (%r8,%rax), %xmm2
        movsd   56(%r8,%rax), %xmm3
        movsd   112(%r8,%rax), %xmm4

        /* R1 */
        movsd   %xmm0, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   c_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   c_6(%rip), %xmm5

        /* R2 */
        movsd   %xmm1, %xmm6
        xorpd   sign_mask(%rip), %xmm6
        movsd   %xmm2, %xmm7
        mulsd   c_5(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   c_2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        divsd   c_6(%rip), %xmm6

        /* R3 */
        movsd   %xmm2, %xmm7
        mulsd   c_2(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   c_5(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        divsd   c_6(%rip), %xmm7

        /* L1 */
        movsd   %xmm0, %xmm8
        xorpd   sign_mask(%rip), %xmm8
        movsd   %xmm1, %xmm9
        mulsd   c_5(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   c_2(%rip), %xmm9
        addsd   %xmm9, %xmm8
        divsd   c_6(%rip), %xmm8

        /* L2 */
        movsd   %xmm1, %xmm9
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm2, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm3, %xmm9
        divsd   c_6(%rip), %xmm9

        /* L3 */
        movsd   %xmm2, %xmm10
        mulsd   c_11(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   c_7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        mulsd   c_2(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   c_6(%rip), %xmm10

        /* b1 */
        movsd   %xmm0, %xmm11
        movsd   %xmm1, %xmm12
        mulsd   c_2(%rip), %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm2, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   c_13_12(%rip), %xmm11

        movsd   %xmm0, %xmm12
        movsd   %xmm1, %xmm13
        mulsd   c_4(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movsd   %xmm2, %xmm13
        mulsd   c_3(%rip), %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   c_0_25(%rip), %xmm12
        addsd   %xmm12, %xmm11

        /* b2 */
        movsd   %xmm1, %xmm12
        movsd   %xmm2, %xmm13
        mulsd   c_2(%rip), %xmm13
        subsd   %xmm13, %xmm12
        addsd   %xmm3, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   c_13_12(%rip), %xmm12

        movsd   %xmm1, %xmm13
        subsd   %xmm3, %xmm13
        mulsd   %xmm13, %xmm13
        mulsd   c_0_25(%rip), %xmm13
        addsd   %xmm13, %xmm12

        /* b3 */
        movsd   %xmm2, %xmm13
        movsd   %xmm3, %xmm14
        mulsd   c_2(%rip), %xmm14
        subsd   %xmm14, %xmm13
        addsd   %xmm4, %xmm13
        mulsd   %xmm13, %xmm13
        mulsd   c_13_12(%rip), %xmm13

        movsd   %xmm2, %xmm14
        mulsd   c_3(%rip), %xmm14
        movsd   %xmm3, %xmm15
        mulsd   c_4(%rip), %xmm15
        subsd   %xmm15, %xmm14
        addsd   %xmm4, %xmm14
        mulsd   %xmm14, %xmm14
        mulsd   c_0_25(%rip), %xmm14
        addsd   %xmm14, %xmm13

        /* tau */
        movsd   %xmm11, %xmm0
        subsd   %xmm13, %xmm0
        andpd   abs_mask(%rip), %xmm0

        /* c1 */
        movsd   %xmm11, %xmm1
        addsd   c_1e_36(%rip), %xmm1
        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        addsd   c_1(%rip), %xmm3

        /* c2 */
        movsd   %xmm12, %xmm1
        addsd   c_1e_36(%rip), %xmm1
        movsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4
        addsd   c_1(%rip), %xmm4

        /* c3 */
        movsd   %xmm13, %xmm1
        addsd   c_1e_36(%rip), %xmm1
        movsd   %xmm0, %xmm14
        divsd   %xmm1, %xmm14
        addsd   c_1(%rip), %xmm14

        /* right weights -> r */
        movsd   %xmm3, %xmm0
        mulsd   c_0_1(%rip), %xmm0
        movsd   %xmm4, %xmm1
        mulsd   c_0_6(%rip), %xmm1
        movsd   %xmm14, %xmm15
        mulsd   c_0_3(%rip), %xmm15
        movsd   %xmm0, %xmm11
        addsd   %xmm1, %xmm11
        addsd   %xmm15, %xmm11
        divsd   %xmm11, %xmm0
        divsd   %xmm11, %xmm1
        divsd   %xmm11, %xmm15
        mulsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm6
        mulsd   %xmm15, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5

        /* left weights -> l */
        movsd   %xmm3, %xmm0
        mulsd   c_0_3(%rip), %xmm0
        movsd   %xmm4, %xmm1
        mulsd   c_0_6(%rip), %xmm1
        movsd   %xmm14, %xmm15
        mulsd   c_0_1(%rip), %xmm15
        movsd   %xmm0, %xmm12
        addsd   %xmm1, %xmm12
        addsd   %xmm15, %xmm12
        divsd   %xmm12, %xmm0
        divsd   %xmm12, %xmm1
        divsd   %xmm12, %xmm15
        mulsd   %xmm0, %xmm8
        mulsd   %xmm1, %xmm9
        mulsd   %xmm15, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8

        /* blend with flat */
        movsd   OFF_FLAT(%rbp), %xmm0
        movsd   c_1(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm0, %xmm3
        mulsd   %xmm8, %xmm3
        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3

        movsd   %xmm0, %xmm4
        mulsd   %xmm5, %xmm4
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm4

        /* monotonicity */
        movsd   %xmm4, %xmm6
        subsd   %xmm2, %xmm6
        movsd   %xmm2, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm6
        ja      .Lmono_ok
        movsd   %xmm2, %xmm3
        movsd   %xmm2, %xmm4
.Lmono_ok:

        cmp     $0, %r12
        jne     .Lnotk0
        movsd   OFF_SMALLDENS(%rbp), %xmm9
        maxsd   %xmm9, %xmm3
        maxsd   %xmm9, %xmm4
        jmp     .Lstore_lr
.Lnotk0:
        cmp     $4, %r12
        jne     .Lstore_lr
        movsd   OFF_SMALLPRES(%rbp), %xmm9
        maxsd   %xmm9, %xmm3
        maxsd   %xmm9, %xmm4
.Lstore_lr:
        mov     %r11, %rdx
        imul    $56, %rdx, %rdx
        add     %rax, %rdx
        movsd   %xmm3, (%r9,%rdx)
        movsd   %xmm4, (%r10,%rdx)

        inc     %r12
        jmp     .Lk_loop
.Lk_done:

        add     $56, %r8
        inc     %r11
        jmp     .Lstep12_loop
.Lstep12_done:

/* ---------------- Step 3 + 4 : Riemann flux + viscosity ---------------- */
        mov     OFF_N(%rbp), %r8
        mov     OFF_RIGHTBUF(%rbp), %r9
        mov     OFF_LEFTBUF(%rbp), %r10
        mov     OFF_SHOCK(%rbp), %r11
        mov     OFF_Q(%rbp), %r12
        mov     OFF_FLUX(%rbp), %r13
        mov     OFF_HYBRID(%rbp), %r14
        xor     %r15, %r15
.Lface_loop:
        cmp     %r8, %r15
        jg      .Lface_done

        mov     %r15, %rax
        imul    $56, %rax, %rax
        lea     (%r9,%rax), %rsi

        mov     %r15, %rdx
        inc     %rdx
        imul    $56, %rdx, %rdx
        lea     (%r10,%rdx), %rdi

        movsd   (%rsi), %xmm0
        minsd   (%rdi), %xmm0
        movsd   32(%rsi), %xmm1
        minsd   32(%rdi), %xmm1
        minsd   %xmm1, %xmm0

        movsd   OFF_TINY(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lnot_tiny

        xorpd   %xmm0, %xmm0
        movsd   %xmm0, OFF_F0(%rbp)
        movsd   %xmm0, OFF_F1(%rbp)
        movsd   %xmm0, OFF_F2(%rbp)
        movsd   %xmm0, OFF_F3(%rbp)
        movsd   %xmm0, OFF_F4(%rbp)
        jmp     .Lriemann_done

.Lnot_tiny:
        movsd   40(%rsi), %xmm0
        mulsd   32(%rsi), %xmm0
        divsd   (%rsi), %xmm0
        sqrtsd  %xmm0, %xmm0

        movsd   8(%rsi), %xmm1
        subsd   %xmm0, %xmm1

        movsd   40(%rdi), %xmm2
        mulsd   32(%rdi), %xmm2
        divsd   (%rdi), %xmm2
        sqrtsd  %xmm2, %xmm2

        movsd   8(%rdi), %xmm3
        subsd   %xmm2, %xmm3

        minsd   %xmm3, %xmm1
        movsd   %xmm1, OFF_SL(%rbp)

        movsd   8(%rsi), %xmm4
        addsd   %xmm0, %xmm4
        movsd   8(%rdi), %xmm5
        addsd   %xmm2, %xmm5
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, OFF_SR(%rbp)

        /* U_L */
        movsd   (%rsi), %xmm0
        movsd   %xmm0, OFF_UL0(%rbp)
        movsd   8(%rsi), %xmm1
        movsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, OFF_UL1(%rbp)
        movsd   16(%rsi), %xmm3
        movsd   %xmm0, %xmm2
        mulsd   %xmm3, %xmm2
        movsd   %xmm2, OFF_UL2(%rbp)
        movsd   24(%rsi), %xmm4
        movsd   %xmm0, %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm2, OFF_UL3(%rbp)
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm2
        movsd   %xmm4, %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2
        mulsd   c_half(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   48(%rsi), %xmm2
        movsd   %xmm2, OFF_UL4(%rbp)

        /* U_R */
        movsd   (%rdi), %xmm0
        movsd   %xmm0, OFF_UR0(%rbp)
        movsd   8(%rdi), %xmm1
        movsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, OFF_UR1(%rbp)
        movsd   16(%rdi), %xmm3
        movsd   %xmm0, %xmm2
        mulsd   %xmm3, %xmm2
        movsd   %xmm2, OFF_UR2(%rbp)
        movsd   24(%rdi), %xmm4
        movsd   %xmm0, %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm2, OFF_UR3(%rbp)
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm2
        movsd   %xmm4, %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2
        mulsd   c_half(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   48(%rdi), %xmm2
        movsd   %xmm2, OFF_UR4(%rbp)

        /* F_L */
        movsd   OFF_UL0(%rbp), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, OFF_FL0(%rbp)
        movsd   OFF_UL1(%rbp), %xmm0
        mulsd   8(%rsi), %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, OFF_FL1(%rbp)
        movsd   OFF_UL2(%rbp), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, OFF_FL2(%rbp)
        movsd   OFF_UL3(%rbp), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, OFF_FL3(%rbp)
        movsd   OFF_UL4(%rbp), %xmm0
        addsd   32(%rsi), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, OFF_FL4(%rbp)

        /* F_R */
        movsd   OFF_UR0(%rbp), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, OFF_FR0(%rbp)
        movsd   OFF_UR1(%rbp), %xmm0
        mulsd   8(%rdi), %xmm0
        addsd   32(%rdi), %xmm0
        movsd   %xmm0, OFF_FR1(%rbp)
        movsd   OFF_UR2(%rbp), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, OFF_FR2(%rbp)
        movsd   OFF_UR3(%rbp), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, OFF_FR3(%rbp)
        movsd   OFF_UR4(%rbp), %xmm0
        addsd   32(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, OFF_FR4(%rbp)

        mov     %r14, %rax
        test    %rax, %rax
        jz      .Lhllc_entry
        mov     %r15, %rax
        mov     (%r11,%rax,8), %rcx
        mov     8(%r11,%rax,8), %rdx
        or      %rdx, %rcx
        jnz     .Lhll_entry
        jmp     .Lhllc_entry

.Lhll_entry:
        movsd   OFF_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .Lcopy_FL
        movsd   OFF_SR(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lcopy_FR

        movsd   OFF_SR(%rbp), %xmm2
        movsd   OFF_SL(%rbp), %xmm3
        movsd   %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        xor     %rcx, %rcx
.Lhll_comp:
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   OFF_FL0(%rbp,%rax), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   OFF_FR0(%rbp,%rax), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   OFF_UR0(%rbp,%rax), %xmm7
        subsd   OFF_UL0(%rbp,%rax), %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm3, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm8, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, OFF_F0(%rbp,%rax)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lhll_comp
        jmp     .Lriemann_done

.Lcopy_FL:
        xor     %rcx, %rcx
.Lcopy_FL_loop:
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   OFF_FL0(%rbp,%rax), %xmm0
        movsd   %xmm0, OFF_F0(%rbp,%rax)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lcopy_FL_loop
        jmp     .Lriemann_done

.Lcopy_FR:
        xor     %rcx, %rcx
.Lcopy_FR_loop:
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   OFF_FR0(%rbp,%rax), %xmm0
        movsd   %xmm0, OFF_F0(%rbp,%rax)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lcopy_FR_loop
        jmp     .Lriemann_done

.Lhllc_entry:
        movsd   OFF_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lcopy_FL
        movsd   OFF_SR(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lcopy_FR

        movsd   OFF_SL(%rbp), %xmm0
        subsd   8(%rsi), %xmm0
        mulsd   (%rsi), %xmm0
        movsd   %xmm0, OFF_LM(%rbp)

        movsd   OFF_SR(%rbp), %xmm0
        subsd   8(%rdi), %xmm0
        mulsd   (%rdi), %xmm0
        movsd   %xmm0, OFF_RM(%rbp)

        movsd   OFF_RM(%rbp), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   OFF_LM(%rbp), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0
        subsd   32(%rdi), %xmm0
        movsd   OFF_RM(%rbp), %xmm1
        subsd   OFF_LM(%rbp), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, OFF_QS(%rbp)

        movsd   OFF_QS(%rbp), %xmm0
        subsd   8(%rsi), %xmm0
        mulsd   OFF_LM(%rbp), %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, OFF_PS(%rbp)

        xorpd   %xmm1, %xmm1
        movsd   OFF_QS(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lhllc_K_L

        /* K = R */
        movsd   OFF_SR(%rbp), %xmm0
        movsd   %xmm0, OFF_S(%rbp)
        movsd   OFF_SR(%rbp), %xmm0
        subsd   8(%rdi), %xmm0
        movsd   %xmm0, OFF_NK(%rbp)
        movsd   OFF_SR(%rbp), %xmm0
        subsd   OFF_QS(%rbp), %xmm0
        movsd   %xmm0, OFF_DK(%rbp)

        movsd   (%rdi), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US0(%rbp)
        mulsd   OFF_QS(%rbp), %xmm0
        movsd   %xmm0, OFF_US1(%rbp)

        movsd   OFF_UR2(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US2(%rbp)

        movsd   OFF_UR3(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US3(%rbp)

        movsd   OFF_UR4(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        movsd   OFF_PS(%rbp), %xmm1
        mulsd   OFF_QS(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   32(%rdi), %xmm1
        mulsd   8(%rdi), %xmm1
        subsd   %xmm1, %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US4(%rbp)

        xor     %rcx, %rcx
.Lhllc_final_R:
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   OFF_US0(%rbp,%rax), %xmm0
        subsd   OFF_UR0(%rbp,%rax), %xmm0
        mulsd   OFF_S(%rbp), %xmm0
        addsd   OFF_FR0(%rbp,%rax), %xmm0
        movsd   %xmm0, OFF_F0(%rbp,%rax)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lhllc_final_R
        jmp     .Lriemann_done

.Lhllc_K_L:
        movsd   OFF_SL(%rbp), %xmm0
        movsd   %xmm0, OFF_S(%rbp)
        movsd   OFF_SL(%rbp), %xmm0
        subsd   8(%rsi), %xmm0
        movsd   %xmm0, OFF_NK(%rbp)
        movsd   OFF_SL(%rbp), %xmm0
        subsd   OFF_QS(%rbp), %xmm0
        movsd   %xmm0, OFF_DK(%rbp)

        movsd   (%rsi), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US0(%rbp)
        mulsd   OFF_QS(%rbp), %xmm0
        movsd   %xmm0, OFF_US1(%rbp)

        movsd   OFF_UL2(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US2(%rbp)

        movsd   OFF_UL3(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US3(%rbp)

        movsd   OFF_UL4(%rbp), %xmm0
        mulsd   OFF_NK(%rbp), %xmm0
        movsd   OFF_PS(%rbp), %xmm1
        mulsd   OFF_QS(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   32(%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        divsd   OFF_DK(%rbp), %xmm0
        movsd   %xmm0, OFF_US4(%rbp)

        xor     %rcx, %rcx
.Lhllc_final_L:
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   OFF_US0(%rbp,%rax), %xmm0
        subsd   OFF_UL0(%rbp,%rax), %xmm0
        mulsd   OFF_S(%rbp), %xmm0
        addsd   OFF_FL0(%rbp,%rax), %xmm0
        movsd   %xmm0, OFF_F0(%rbp,%rax)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lhllc_final_L
        jmp     .Lriemann_done

.Lriemann_done:
        /* ---- artificial viscosity ---- */
        mov     %r15, %rax
        add     $2, %rax
        imul    $56, %rax, %rax
        lea     (%r12,%rax), %rcx
        lea     56(%rcx), %rdx

        movsd   8(%rcx), %xmm0
        subsd   8(%rdx), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   OFF_CVISC(%rbp), %xmm0

        movsd   (%rcx), %xmm1
        subsd   (%rdx), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   OFF_F0(%rbp), %xmm1
        movsd   %xmm1, OFF_F0(%rbp)

        movsd   (%rcx), %xmm1
        mulsd   8(%rcx), %xmm1
        movsd   (%rdx), %xmm2
        mulsd   8(%rdx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   OFF_F1(%rbp), %xmm1
        movsd   %xmm1, OFF_F1(%rbp)

        movsd   (%rcx), %xmm1
        mulsd   16(%rcx), %xmm1
        movsd   (%rdx), %xmm2
        mulsd   16(%rdx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   OFF_F2(%rbp), %xmm1
        movsd   %xmm1, OFF_F2(%rbp)

        movsd   (%rcx), %xmm1
        mulsd   24(%rcx), %xmm1
        movsd   (%rdx), %xmm2
        mulsd   24(%rdx), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   OFF_F3(%rbp), %xmm1
        movsd   %xmm1, OFF_F3(%rbp)

        movsd   8(%rcx), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rcx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rcx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   c_half(%rip), %xmm1
        mulsd   (%rcx), %xmm1
        addsd   48(%rcx), %xmm1

        movsd   8(%rdx), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rdx), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rdx), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   c_half(%rip), %xmm2
        mulsd   (%rdx), %xmm2
        addsd   48(%rdx), %xmm2

        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   OFF_F4(%rbp), %xmm1
        movsd   %xmm1, OFF_F4(%rbp)

        mov     %r15, %rax
        imul    $40, %rax, %rax
        movsd   OFF_F0(%rbp), %xmm1
        movsd   %xmm1, (%r13,%rax)
        movsd   OFF_F1(%rbp), %xmm1
        movsd   %xmm1, 8(%r13,%rax)
        movsd   OFF_F2(%rbp), %xmm1
        movsd   %xmm1, 16(%r13,%rax)
        movsd   OFF_F3(%rbp), %xmm1
        movsd   %xmm1, 24(%r13,%rax)
        movsd   OFF_F4(%rbp), %xmm1
        movsd   %xmm1, 32(%r13,%rax)

        inc     %r15
        jmp     .Lface_loop
.Lface_done:

        lea     -32(%rbp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret
        .size ni_faceflux, .-ni_faceflux
