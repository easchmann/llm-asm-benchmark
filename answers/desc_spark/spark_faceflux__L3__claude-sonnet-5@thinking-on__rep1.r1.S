/* spark_faceflux.S
 * x86-64 AT&T syntax implementation.
 */

        .section .rodata
        .align 16
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .align 8
const_1:        .double 1.0
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_7:        .double 7.0
const_10:       .double 10.0
const_11:       .double 11.0
const_half:     .double 0.5
const_1_6:      .double 0.16666666666666666
const_13_12:    .double 1.0833333333333333
const_1_4:      .double 0.25
const_1e_36:    .double 1e-36
const_1e_99:    .double 1e-99
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3

/* constant-area offsets (relative to r12) */
.equ C_TINY,        0
.equ C_SMALLDENS,   8
.equ C_SMALLPRES,   16
.equ C_CVISC,        24
.equ C_HYBRID,       32
.equ C_VALBASE,      40
.equ C_FLATBASE,     48
.equ C_QLEFTBASE,    56
.equ C_QRIGHTBASE,   64

/* phase3 scratch (reused region) */
.equ T_B1,     72
.equ T_B2,     80
.equ T_B3,     88
.equ T_TAU,    96
.equ T_C1,     104
.equ T_C2,     112
.equ T_C3,     120
.equ T_RP1,    128
.equ T_RP2,    136
.equ T_RP3,    144
.equ T_LP1,    152
.equ T_LP2,    160
.equ T_LP3,    168
.equ T_RIGHT,  176
.equ T_LEFT,   184
.equ T_COEFF,  192

/* phase4 scratch (reused region, same base) */
.equ R_RHOL,   72
.equ R_UL,     80
.equ R_VL,     88
.equ R_WL,     96
.equ R_PL,     104
.equ R_GAMMAL, 112
.equ R_EINTL,  120
.equ R_RHOR,   128
.equ R_UR,     136
.equ R_VR,     144
.equ R_WR,     152
.equ R_PR,     160
.equ R_GAMMAR, 168
.equ R_EINTR,  176
.equ R_EL,     184
.equ R_ER,     192
.equ R_AL,     200
.equ R_AR,     208
.equ R_CONSL,  216
.equ R_CONSR,  256
.equ R_FLUXL,  296
.equ R_FLUXR,  336
.equ R_SL,     376
.equ R_SR,     384
.equ R_QS,     392
.equ R_PS,     400
.equ R_SCHOSEN, 408
.equ R_RFACTOR, 416
.equ R_STAR,    424
.equ R_FACEFLUX, 464
.equ R_NU,       504
.equ R_CONSA,    512
.equ R_CONSB,    552

.equ DATA_START, 664

        .section .text
        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        mov     %rsp, %rbp

        mov     %rdi, %r13              /* n */
        mov     %rsi, %r14              /* q */
        mov     %rdx, %r15              /* shock */
        mov     %rcx, %r11              /* hybrid (temp) */
        mov     %r8, %rbx               /* flux */

        mov     %r13, %rax
        add     $4, %rax
        mov     %rax, %r9               /* n4 = n+4 */
        mov     %r13, %rax
        add     $2, %rax
        mov     %rax, %r10              /* n2 = n+2 */

        mov     %r9, %rax
        imul    $8, %rax
        mov     %r10, %rcx
        imul    $8, %rcx
        add     %rcx, %rax
        mov     %r10, %rcx
        imul    $112, %rcx
        add     %rcx, %rax
        add     $DATA_START, %rax
        add     $15, %rax
        and     $-16, %rax
        sub     %rax, %rsp
        mov     %rsp, %r12

        movsd   %xmm0, C_TINY(%r12)
        movsd   %xmm1, C_SMALLDENS(%r12)
        movsd   %xmm2, C_SMALLPRES(%r12)
        movsd   %xmm3, C_CVISC(%r12)
        mov     %r11, C_HYBRID(%r12)

        lea     DATA_START(%r12), %rax
        mov     %rax, C_VALBASE(%r12)
        mov     %r9, %rcx
        imul    $8, %rcx
        add     %rcx, %rax
        mov     %rax, C_FLATBASE(%r12)
        mov     %r10, %rcx
        imul    $8, %rcx
        add     %rcx, %rax
        mov     %rax, C_QLEFTBASE(%r12)
        mov     %r10, %rcx
        imul    $56, %rcx
        add     %rcx, %rax
        mov     %rax, C_QRIGHTBASE(%r12)

        /* ===================== Phase 1: val[j] for j=-2..n+1 ===================== */
        mov     $-2, %r8
.Lp1_loop:
        mov     %r13, %rax
        add     $1, %rax
        cmp     %rax, %r8
        jg      .Lp1_done

        lea     5(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        movsd   32(%rax), %xmm0         /* P(j+1) */
        movsd   8(%rax), %xmm5          /* u(j+1) */

        lea     3(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        movsd   32(%rax), %xmm1         /* P(j-1) */
        movsd   8(%rax), %xmm6          /* u(j-1) */

        lea     6(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        movsd   32(%rax), %xmm2         /* P(j+2) */

        lea     2(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        movsd   32(%rax), %xmm3         /* P(j-2) */

        lea     4(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        movsd   32(%rax), %xmm4         /* P(j) */
        movsd   40(%rax), %xmm7         /* gamma(j) */

        movsd   %xmm0, %xmm8
        subsd   %xmm1, %xmm8
        andpd   abs_mask(%rip), %xmm8    /* d */

        movsd   %xmm2, %xmm9
        subsd   %xmm3, %xmm9
        andpd   abs_mask(%rip), %xmm9    /* |P(j+2)-P(j-2)| */

        movsd   const_1e_99(%rip), %xmm10
        maxsd   %xmm10, %xmm9
        movsd   %xmm8, %xmm11
        divsd   %xmm9, %xmm11            /* beta */

        movsd   %xmm7, %xmm12
        mulsd   %xmm4, %xmm12
        movsd   %xmm8, %xmm13
        divsd   %xmm12, %xmm13           /* z */

        comisd  %xmm6, %xmm5
        jae     .Lp1_valone

        movsd   const_0_85(%rip), %xmm14
        subsd   %xmm11, %xmm14
        mulsd   const_10(%rip), %xmm14
        xorpd   %xmm15, %xmm15
        maxsd   %xmm15, %xmm14
        movsd   const_1(%rip), %xmm15
        minsd   %xmm15, %xmm14

        movsd   const_0_75(%rip), %xmm0
        subsd   %xmm13, %xmm0
        mulsd   const_2(%rip), %xmm0
        movsd   const_1(%rip), %xmm1
        minsd   %xmm1, %xmm0

        maxsd   %xmm0, %xmm14
        jmp     .Lp1_store

.Lp1_valone:
        movsd   const_1(%rip), %xmm14

.Lp1_store:
        mov     C_VALBASE(%r12), %rax
        lea     2(%r8), %rdx
        imul    $8, %rdx
        movsd   %xmm14, (%rax,%rdx)

        add     $1, %r8
        jmp     .Lp1_loop
.Lp1_done:

        /* ===================== Phase 2: flat[c] for c=-1..n ===================== */
        mov     $-1, %r8
.Lp2_loop:
        cmp     %r13, %r8
        jg      .Lp2_done
        mov     C_VALBASE(%r12), %rax
        lea     1(%r8), %rdx
        imul    $8, %rdx
        movsd   (%rax,%rdx), %xmm0
        lea     2(%r8), %rdx
        imul    $8, %rdx
        movsd   (%rax,%rdx), %xmm1
        minsd   %xmm1, %xmm0
        lea     3(%r8), %rdx
        imul    $8, %rdx
        movsd   (%rax,%rdx), %xmm1
        minsd   %xmm1, %xmm0
        mov     C_FLATBASE(%r12), %rdx
        lea     1(%r8), %rcx
        imul    $8, %rcx
        movsd   %xmm0, (%rdx,%rcx)
        add     $1, %r8
        jmp     .Lp2_loop
.Lp2_done:

        /* ===================== Phase 3: reconstruction ===================== */
        mov     $-1, %r8
.Lp3_cloop:
        cmp     %r13, %r8
        jg      .Lp3_done

        lea     2(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %r9

        lea     3(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %r10

        lea     4(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %r11

        lea     5(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %rsi

        lea     6(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %rdi

        mov     C_FLATBASE(%r12), %rax
        lea     1(%r8), %rdx
        imul    $8, %rdx
        movsd   (%rax,%rdx), %xmm0
        movsd   %xmm0, T_COEFF(%r12)

        mov     $0, %rcx
.Lp3_vloop:
        cmp     $7, %rcx
        jge     .Lp3_vdone
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   (%r9,%rax), %xmm0
        movsd   (%r10,%rax), %xmm1
        movsd   (%r11,%rax), %xmm2
        movsd   (%rsi,%rax), %xmm3
        movsd   (%rdi,%rax), %xmm4

        /* b1 */
        movsd   %xmm1, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_13_12(%rip), %xmm6
        movsd   %xmm6, %xmm7

        movsd   %xmm1, %xmm5
        mulsd   const_4(%rip), %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        movsd   %xmm2, %xmm8
        mulsd   const_3(%rip), %xmm8
        addsd   %xmm8, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movsd   %xmm7, T_B1(%r12)

        /* b2 */
        movsd   %xmm2, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_13_12(%rip), %xmm6
        movsd   %xmm6, %xmm7

        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movsd   %xmm7, T_B2(%r12)

        /* b3 */
        movsd   %xmm3, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_13_12(%rip), %xmm6
        movsd   %xmm6, %xmm7

        movsd   %xmm2, %xmm6
        mulsd   const_3(%rip), %xmm6
        movsd   %xmm3, %xmm8
        mulsd   const_4(%rip), %xmm8
        subsd   %xmm8, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   const_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm7
        movsd   %xmm7, T_B3(%r12)

        movsd   T_B1(%r12), %xmm5
        subsd   T_B3(%r12), %xmm5
        andpd   abs_mask(%rip), %xmm5
        movsd   %xmm5, T_TAU(%r12)

        movsd   T_B1(%r12), %xmm6
        addsd   const_1e_36(%rip), %xmm6
        movsd   T_TAU(%r12), %xmm5
        divsd   %xmm6, %xmm5
        addsd   const_1(%rip), %xmm5
        movsd   %xmm5, T_C1(%r12)

        movsd   T_B2(%r12), %xmm6
        addsd   const_1e_36(%rip), %xmm6
        movsd   T_TAU(%r12), %xmm5
        divsd   %xmm6, %xmm5
        addsd   const_1(%rip), %xmm5
        movsd   %xmm5, T_C2(%r12)

        movsd   T_B3(%r12), %xmm6
        addsd   const_1e_36(%rip), %xmm6
        movsd   T_TAU(%r12), %xmm5
        divsd   %xmm6, %xmm5
        addsd   const_1(%rip), %xmm5
        movsd   %xmm5, T_C3(%r12)

        /* right polys */
        movsd   %xmm0, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   const_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   const_11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_RP1(%r12)

        movsd   %xmm2, %xmm5
        mulsd   const_5(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   const_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_RP2(%r12)

        movsd   %xmm2, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   const_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_RP3(%r12)

        /* left polys */
        movsd   %xmm1, %xmm5
        mulsd   const_5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   const_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_LP1(%r12)

        movsd   %xmm1, %xmm5
        mulsd   const_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   const_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_LP2(%r12)

        movsd   %xmm2, %xmm5
        mulsd   const_11(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   const_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   const_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_1_6(%rip), %xmm5
        movsd   %xmm5, T_LP3(%r12)

        /* weighted right */
        movsd   T_C1(%r12), %xmm5
        mulsd   const_0_1(%rip), %xmm5
        movsd   T_C2(%r12), %xmm6
        mulsd   const_0_6(%rip), %xmm6
        movsd   T_C3(%r12), %xmm7
        mulsd   const_0_3(%rip), %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8

        movsd   T_RP1(%r12), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   T_RP2(%r12), %xmm10
        mulsd   %xmm6, %xmm10
        movsd   T_RP3(%r12), %xmm11
        mulsd   %xmm7, %xmm11
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, T_RIGHT(%r12)

        /* weighted left */
        movsd   T_C1(%r12), %xmm5
        mulsd   const_0_3(%rip), %xmm5
        movsd   T_C2(%r12), %xmm6
        mulsd   const_0_6(%rip), %xmm6
        movsd   T_C3(%r12), %xmm7
        mulsd   const_0_1(%rip), %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8

        movsd   T_LP1(%r12), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   T_LP2(%r12), %xmm10
        mulsd   %xmm6, %xmm10
        movsd   T_LP3(%r12), %xmm11
        mulsd   %xmm7, %xmm11
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9
        divsd   %xmm8, %xmm9
        movsd   %xmm9, T_LEFT(%r12)

        movsd   T_COEFF(%r12), %xmm5
        movsd   const_1(%rip), %xmm6
        subsd   %xmm5, %xmm6

        movsd   T_RIGHT(%r12), %xmm7
        mulsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm6, %xmm8
        addsd   %xmm8, %xmm7

        movsd   T_LEFT(%r12), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   %xmm2, %xmm8
        mulsd   %xmm6, %xmm8
        addsd   %xmm8, %xmm9

        movsd   %xmm7, %xmm10
        subsd   %xmm2, %xmm10
        movsd   %xmm2, %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm12, %xmm12
        comisd  %xmm12, %xmm10
        ja      .Lp3_keep
        movsd   %xmm2, %xmm7
        movsd   %xmm2, %xmm9
.Lp3_keep:
        cmp     $0, %rcx
        jne     .Lp3_checkpres
        movsd   C_SMALLDENS(%r12), %xmm13
        maxsd   %xmm13, %xmm7
        maxsd   %xmm13, %xmm9
        jmp     .Lp3_store
.Lp3_checkpres:
        cmp     $4, %rcx
        jne     .Lp3_store
        movsd   C_SMALLPRES(%r12), %xmm13
        maxsd   %xmm13, %xmm7
        maxsd   %xmm13, %xmm9
.Lp3_store:
        mov     C_QLEFTBASE(%r12), %rdx
        lea     1(%r8), %rax
        imul    $56, %rax
        add     %rax, %rdx
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   %xmm9, (%rdx,%rax)

        mov     C_QRIGHTBASE(%r12), %rdx
        lea     1(%r8), %rax
        imul    $56, %rax
        add     %rax, %rdx
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   %xmm7, (%rdx,%rax)

        add     $1, %rcx
        jmp     .Lp3_vloop
.Lp3_vdone:
        add     $1, %r8
        jmp     .Lp3_cloop
.Lp3_done:

        /* ===================== Phase 4: faces 0..n ===================== */
        mov     $0, %r8
.Lp4_loop:
        cmp     %r13, %r8
        jg      .Lp4_done

        mov     C_QRIGHTBASE(%r12), %rax
        mov     %r8, %rdx
        imul    $56, %rdx
        add     %rdx, %rax
        mov     %rax, %r9               /* leftptr */

        mov     C_QLEFTBASE(%r12), %rax
        lea     1(%r8), %rdx
        imul    $56, %rdx
        add     %rdx, %rax
        mov     %rax, %r10              /* rightptr */

        movsd   (%r9), %xmm0
        movsd   %xmm0, R_RHOL(%r12)
        movsd   8(%r9), %xmm0
        movsd   %xmm0, R_UL(%r12)
        movsd   16(%r9), %xmm0
        movsd   %xmm0, R_VL(%r12)
        movsd   24(%r9), %xmm0
        movsd   %xmm0, R_WL(%r12)
        movsd   32(%r9), %xmm0
        movsd   %xmm0, R_PL(%r12)
        movsd   40(%r9), %xmm0
        movsd   %xmm0, R_GAMMAL(%r12)
        movsd   48(%r9), %xmm0
        movsd   %xmm0, R_EINTL(%r12)

        movsd   (%r10), %xmm0
        movsd   %xmm0, R_RHOR(%r12)
        movsd   8(%r10), %xmm0
        movsd   %xmm0, R_UR(%r12)
        movsd   16(%r10), %xmm0
        movsd   %xmm0, R_VR(%r12)
        movsd   24(%r10), %xmm0
        movsd   %xmm0, R_WR(%r12)
        movsd   32(%r10), %xmm0
        movsd   %xmm0, R_PR(%r12)
        movsd   40(%r10), %xmm0
        movsd   %xmm0, R_GAMMAR(%r12)
        movsd   48(%r10), %xmm0
        movsd   %xmm0, R_EINTR(%r12)

        mov     $0, %r11
        xorpd   %xmm1, %xmm1
        movsd   C_TINY(%r12), %xmm2

        movsd   R_RHOL(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lp4_chk1
        comisd  %xmm2, %xmm0
        jae     .Lp4_chk1
        mov     $1, %r11
.Lp4_chk1:
        movsd   R_RHOR(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lp4_chk2
        comisd  %xmm2, %xmm0
        jae     .Lp4_chk2
        mov     $1, %r11
.Lp4_chk2:
        movsd   R_PL(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lp4_chk3
        comisd  %xmm2, %xmm0
        jae     .Lp4_chk3
        mov     $1, %r11
.Lp4_chk3:
        movsd   R_PR(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lp4_chk4
        comisd  %xmm2, %xmm0
        jae     .Lp4_chk4
        mov     $1, %r11
.Lp4_chk4:
        cmp     $0, %r11
        jne     .Lp4_zero

        movsd   R_GAMMAL(%r12), %xmm0
        mulsd   R_PL(%r12), %xmm0
        divsd   R_RHOL(%r12), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, R_AL(%r12)

        movsd   R_GAMMAR(%r12), %xmm0
        mulsd   R_PR(%r12), %xmm0
        divsd   R_RHOR(%r12), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, R_AR(%r12)

        movsd   R_UL(%r12), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   R_VL(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   R_WL(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   R_RHOL(%r12), %xmm0
        mulsd   const_half(%rip), %xmm0
        addsd   R_EINTL(%r12), %xmm0
        movsd   %xmm0, R_EL(%r12)

        movsd   R_UR(%r12), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   R_VR(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   R_WR(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   R_RHOR(%r12), %xmm0
        mulsd   const_half(%rip), %xmm0
        addsd   R_EINTR(%r12), %xmm0
        movsd   %xmm0, R_ER(%r12)

        movsd   R_RHOL(%r12), %xmm0
        movsd   %xmm0, R_CONSL(%r12)
        movsd   R_UL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 224(%r12)
        movsd   R_VL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 232(%r12)
        movsd   R_WL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 240(%r12)
        movsd   R_EL(%r12), %xmm1
        movsd   %xmm1, 248(%r12)

        movsd   R_RHOR(%r12), %xmm0
        movsd   %xmm0, R_CONSR(%r12)
        movsd   R_UR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 264(%r12)
        movsd   R_VR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 272(%r12)
        movsd   R_WR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 280(%r12)
        movsd   R_ER(%r12), %xmm1
        movsd   %xmm1, 288(%r12)

        movsd   224(%r12), %xmm0
        movsd   %xmm0, R_FLUXL(%r12)
        movsd   R_UL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   R_PL(%r12), %xmm1
        movsd   %xmm1, 304(%r12)
        movsd   R_VL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 312(%r12)
        movsd   R_WL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 320(%r12)
        movsd   R_EL(%r12), %xmm1
        addsd   R_PL(%r12), %xmm1
        mulsd   R_UL(%r12), %xmm1
        movsd   %xmm1, 328(%r12)

        movsd   264(%r12), %xmm0
        movsd   %xmm0, R_FLUXR(%r12)
        movsd   R_UR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   R_PR(%r12), %xmm1
        movsd   %xmm1, 344(%r12)
        movsd   R_VR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 352(%r12)
        movsd   R_WR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 360(%r12)
        movsd   R_ER(%r12), %xmm1
        addsd   R_PR(%r12), %xmm1
        mulsd   R_UR(%r12), %xmm1
        movsd   %xmm1, 368(%r12)

        movsd   R_UL(%r12), %xmm0
        subsd   R_AL(%r12), %xmm0
        movsd   R_UR(%r12), %xmm1
        subsd   R_AR(%r12), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, R_SL(%r12)

        movsd   R_UL(%r12), %xmm0
        addsd   R_AL(%r12), %xmm0
        movsd   R_UR(%r12), %xmm1
        addsd   R_AR(%r12), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, R_SR(%r12)

        mov     C_HYBRID(%r12), %rax
        cmp     $0, %rax
        je      .Lp4_hllc

        movq    (%r15,%r8,8), %rax
        lea     1(%r8), %rdx
        movq    (%r15,%rdx,8), %rcx
        or      %rax, %rcx
        cmp     $0, %rcx
        je      .Lp4_hllc

        xorpd   %xmm1, %xmm1
        movsd   R_SL(%r12), %xmm0
        comisd  %xmm1, %xmm0
        ja      .Lp4_hll_left
        movsd   R_SR(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lp4_hll_right

        mov     $0, %rcx
.Lp4_hll_mid:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_SR(%r12), %xmm0
        mulsd   R_FLUXL(%r12,%rax,1), %xmm0
        movsd   R_SL(%r12), %xmm1
        mulsd   R_FLUXR(%r12,%rax,1), %xmm1
        subsd   %xmm1, %xmm0
        movsd   R_SR(%r12), %xmm1
        mulsd   R_SL(%r12), %xmm1
        movsd   R_CONSR(%r12,%rax,1), %xmm2
        subsd   R_CONSL(%r12,%rax,1), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        movsd   R_SR(%r12), %xmm1
        subsd   R_SL(%r12), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_hll_mid

.Lp4_hll_left:
        mov     $0, %rcx
.Lp4_hll_left_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_FLUXL(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_hll_left_loop

.Lp4_hll_right:
        mov     $0, %rcx
.Lp4_hll_right_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_FLUXR(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_hll_right_loop

.Lp4_hllc:
        xorpd   %xmm1, %xmm1
        movsd   R_SL(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lp4_hllc_notleft
        mov     $0, %rcx
.Lp4_hllc_left_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_FLUXL(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_hllc_left_loop

.Lp4_hllc_notleft:
        movsd   R_SR(%r12), %xmm0
        subsd   R_UR(%r12), %xmm0
        movsd   R_RHOR(%r12), %xmm1
        mulsd   R_UR(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, %xmm2

        movsd   R_SL(%r12), %xmm0
        subsd   R_UL(%r12), %xmm0
        movsd   R_RHOL(%r12), %xmm1
        mulsd   R_UL(%r12), %xmm1
        mulsd   %xmm0, %xmm1
        subsd   %xmm1, %xmm2

        movsd   R_PL(%r12), %xmm1
        addsd   %xmm1, %xmm2
        movsd   R_PR(%r12), %xmm1
        subsd   %xmm1, %xmm2

        movsd   R_SR(%r12), %xmm0
        subsd   R_UR(%r12), %xmm0
        mulsd   R_RHOR(%r12), %xmm0
        movsd   R_SL(%r12), %xmm1
        subsd   R_UL(%r12), %xmm1
        mulsd   R_RHOL(%r12), %xmm1
        subsd   %xmm1, %xmm0

        divsd   %xmm0, %xmm2
        movsd   %xmm2, R_QS(%r12)

        movsd   R_SL(%r12), %xmm0
        subsd   R_UL(%r12), %xmm0
        mulsd   R_RHOL(%r12), %xmm0
        movsd   R_QS(%r12), %xmm1
        subsd   R_UL(%r12), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   R_PL(%r12), %xmm0
        movsd   %xmm0, R_PS(%r12)

        xorpd   %xmm1, %xmm1
        movsd   R_QS(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lp4_hllc_qspos
        movsd   R_SR(%r12), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lp4_hllc_srpos
        mov     $0, %rcx
.Lp4_hllc_rf_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_FLUXR(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_hllc_rf_loop

.Lp4_hllc_qspos:
        movsd   R_SL(%r12), %xmm0
        movsd   %xmm0, R_SCHOSEN(%r12)
        jmp     .Lp4_star_left
.Lp4_hllc_srpos:
        movsd   R_SR(%r12), %xmm0
        movsd   %xmm0, R_SCHOSEN(%r12)
        jmp     .Lp4_star_right

.Lp4_star_left:
        movsd   R_SCHOSEN(%r12), %xmm0
        movsd   %xmm0, %xmm2
        subsd   R_QS(%r12), %xmm2
        movsd   %xmm0, %xmm1
        subsd   R_UL(%r12), %xmm1
        divsd   %xmm2, %xmm1
        movsd   %xmm1, R_RFACTOR(%r12)

        movsd   R_RHOL(%r12), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, R_STAR(%r12)

        movsd   %xmm4, %xmm5
        mulsd   R_QS(%r12), %xmm5
        movsd   %xmm5, 432(%r12)

        movsd   R_VL(%r12), %xmm5
        mulsd   %xmm3, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 440(%r12)

        movsd   R_WL(%r12), %xmm5
        mulsd   %xmm3, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 448(%r12)

        movsd   R_EL(%r12), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   R_PS(%r12), %xmm6
        mulsd   R_QS(%r12), %xmm6
        movsd   R_PL(%r12), %xmm7
        mulsd   R_UL(%r12), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 456(%r12)

        mov     $0, %rcx
.Lp4_lstar_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_STAR(%r12,%rax,1), %xmm0
        subsd   R_CONSL(%r12,%rax,1), %xmm0
        mulsd   R_SCHOSEN(%r12), %xmm0
        addsd   R_FLUXL(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_lstar_loop

.Lp4_star_right:
        movsd   R_SCHOSEN(%r12), %xmm0
        movsd   %xmm0, %xmm2
        subsd   R_QS(%r12), %xmm2
        movsd   %xmm0, %xmm1
        subsd   R_UR(%r12), %xmm1
        divsd   %xmm2, %xmm1
        movsd   %xmm1, R_RFACTOR(%r12)

        movsd   R_RHOR(%r12), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, R_STAR(%r12)

        movsd   %xmm4, %xmm5
        mulsd   R_QS(%r12), %xmm5
        movsd   %xmm5, 432(%r12)

        movsd   R_VR(%r12), %xmm5
        mulsd   %xmm3, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 440(%r12)

        movsd   R_WR(%r12), %xmm5
        mulsd   %xmm3, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 448(%r12)

        movsd   R_ER(%r12), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   R_PS(%r12), %xmm6
        mulsd   R_QS(%r12), %xmm6
        movsd   R_PR(%r12), %xmm7
        mulsd   R_UR(%r12), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 456(%r12)

        mov     $0, %rcx
.Lp4_rstar_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_STAR(%r12,%rax,1), %xmm0
        subsd   R_CONSR(%r12,%rax,1), %xmm0
        mulsd   R_SCHOSEN(%r12), %xmm0
        addsd   R_FLUXR(%r12,%rax,1), %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_rstar_loop

.Lp4_zero:
        mov     $0, %rcx
.Lp4_zero_loop:
        cmp     $5, %rcx
        jge     .Lp4_visc
        mov     %rcx, %rax
        shl     $3, %rax
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, R_FACEFLUX(%r12,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_zero_loop

.Lp4_visc:
        lea     3(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %r9               /* cellA = q(f-1) */

        lea     4(%r8), %rax
        imul    $56, %rax
        add     %r14, %rax
        mov     %rax, %r10              /* cellB = q(f) */

        movsd   8(%r9), %xmm0
        movsd   8(%r10), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        xorpd   %xmm3, %xmm3
        maxsd   %xmm3, %xmm2
        movsd   C_CVISC(%r12), %xmm4
        mulsd   %xmm4, %xmm2
        movsd   %xmm2, R_NU(%r12)

        movsd   (%r9), %xmm0
        movsd   %xmm0, R_CONSA(%r12)
        movsd   8(%r9), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 520(%r12)
        movsd   16(%r9), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 528(%r12)
        movsd   24(%r9), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 536(%r12)
        movsd   8(%r9), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r9), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r9), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   const_half(%rip), %xmm1
        addsd   48(%r9), %xmm1
        movsd   %xmm1, 544(%r12)

        movsd   (%r10), %xmm0
        movsd   %xmm0, R_CONSB(%r12)
        movsd   8(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 560(%r12)
        movsd   16(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 568(%r12)
        movsd   24(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 576(%r12)
        movsd   8(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   const_half(%rip), %xmm1
        addsd   48(%r10), %xmm1
        movsd   %xmm1, 584(%r12)

        mov     %r8, %rdx
        imul    $40, %rdx
        add     %rbx, %rdx

        mov     $0, %rcx
.Lp4_visc_add_loop:
        cmp     $5, %rcx
        jge     .Lp4_next
        mov     %rcx, %rax
        shl     $3, %rax
        movsd   R_CONSA(%r12,%rax,1), %xmm0
        subsd   R_CONSB(%r12,%rax,1), %xmm0
        mulsd   R_NU(%r12), %xmm0
        addsd   R_FACEFLUX(%r12,%rax,1), %xmm0
        movsd   %xmm0, (%rdx,%rax,1)
        add     $1, %rcx
        jmp     .Lp4_visc_add_loop

.Lp4_next:
        add     $1, %r8
        jmp     .Lp4_loop
.Lp4_done:

        mov     %rbp, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size spark_faceflux, .-spark_faceflux
