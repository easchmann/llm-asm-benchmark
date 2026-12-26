/* call-id: 803391 */
.text
.section .rodata
.align 16
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Leta:       .double 1e-99
.Lone:       .double 1.0
.Lhalf:      .double 0.5
.Lc085:      .double 0.85
.Lc075:      .double 0.75
.Linv010:    .double 10.0
.Linv050:    .double 2.0
.Lc13_12:    .double 1.0833333333333333
.Lc1_4:      .double 0.25
.Leps36:     .double 1e-36
.Lg_p0:      .double 0.1
.Lg_p1:      .double 0.6
.Lg_p2:      .double 0.3
.Lg_m0:      .double 0.3
.Lg_m1:      .double 0.6
.Lg_m2:      .double 0.1
.Lc1_3:      .double 0.3333333333333333
.Lc7_6:      .double 1.1666666666666667
.Lc11_6:     .double 1.8333333333333333
.Lc1_6:      .double 0.16666666666666666
.Lc5_6:      .double 0.8333333333333334
.Lthree:     .double 3.0
.Lfour:      .double 4.0

.text
.globl ni_faceflux
.type ni_faceflux,@function

.equ S_HYBRID,  -8
.equ S_TINY,    -16
.equ S_SMALLD,  -24
.equ S_SMALLP,  -32
.equ S_CVISC,   -40
.equ S_QMBASE,  -48
.equ S_FBASE,   -56
.equ S_BYTESPA, -64
.equ S_ORIGRSP, -72

.equ S_P1, -80
.equ S_P2, -88
.equ S_P3, -96
.equ S_M1, -104
.equ S_M2, -112
.equ S_M3, -120
.equ S_PTR_M2, -128
.equ S_PTR_M1, -136
.equ S_PTR_0,  -144
.equ S_PTR_P1, -152
.equ S_PTR_P2, -160
.equ S_FC,     -168
.equ S_OMFC,   -176
.equ S_T0,     -184
.equ S_T1,     -192
.equ S_T2,     -200
.equ S_T3,     -208
.equ S_HFLAG,  -216
.equ S_DST_QP, -224
.equ S_DST_QM, -232

.equ S_VL,   -400   /* 7 doubles, -400..-344 */
.equ S_VR,   -464   /* 7 doubles, -464..-408 */
.equ S_FL,   -520
.equ S_FR,   -560
.equ S_UL,   -600
.equ S_UR,   -640
.equ S_USL,  -680
.equ S_USR,  -720
.equ S_FOUT, -760

.equ FIXED_REGION, 1024

.macro QPTR reg, cidx
    lea     3(\cidx), \reg
    imul    $56, \reg, \reg
    add     %r13, \reg
.endm

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %r8,  %r15

    sub     $48, %rsp
    mov     %rcx, 0(%rsp)
    movsd   %xmm0, 8(%rsp)
    movsd   %xmm1, 16(%rsp)
    movsd   %xmm2, 24(%rsp)
    movsd   %xmm3, 32(%rsp)

    mov     %rsp, %rax          /* save pointer to the 48-byte stash area */
    sub     $FIXED_REGION, %rsp
    lea     FIXED_REGION(%rsp), %rbp

    mov     %rax, S_ORIGRSP(%rbp)   /* rsp value right before fixed-region sub; restoring
                                        rsp to this value after popping stash is enough
                                        because stash area (48 bytes) will just be reclaimed too;
                                        we point to the start of the 48-byte stash which is
                                        the rsp value right after the 6 pushes. */

    mov     0(%rax), %rdx
    mov     %rdx, S_HYBRID(%rbp)
    movsd   8(%rax), %xmm4
    movsd   %xmm4, S_TINY(%rbp)
    movsd   16(%rax), %xmm4
    movsd   %xmm4, S_SMALLD(%rbp)
    movsd   24(%rax), %xmm4
    movsd   %xmm4, S_SMALLP(%rbp)
    movsd   32(%rax), %xmm4
    movsd   %xmm4, S_CVISC(%rbp)

    lea     2(%r12), %rax
    imul    $56, %rax, %rax
    mov     %rax, S_BYTESPA(%rbp)

    lea     2(%r12), %rcx
    imul    $8, %rcx, %rcx

    lea     (%rax,%rax), %rdx
    add     %rcx, %rdx
    add     $63, %rdx
    and     $-32, %rdx
    sub     %rdx, %rsp
    mov     %rsp, %rbx
    lea     (%rbx,%rax), %rdx
    mov     %rdx, S_QMBASE(%rbp)
    lea     (%rdx,%rax), %rdx
    mov     %rdx, S_FBASE(%rbp)

    /* ============ Pass 1: flatten coefficient f_C, C=-1..n ============ */
    mov     $-1, %r9
.Lf_loop:
    cmp     %r12, %r9
    jg      .Lf_done

    mov     %r9, %rax
    sub     $2, %rax
    QPTR    %rsi, %rax
    movsd   32(%rsi), %xmm0

    mov     %r9, %rax
    sub     $1, %rax
    QPTR    %rsi, %rax
    movsd   32(%rsi), %xmm1

    QPTR    %rsi, %r9
    movsd   32(%rsi), %xmm2
    movsd   40(%rsi), %xmm3
    movsd   8(%rsi), %xmm9

    mov     %r9, %rax
    add     $1, %rax
    QPTR    %rsi, %rax
    movsd   32(%rsi), %xmm4
    movsd   8(%rsi), %xmm10

    mov     %r9, %rax
    add     $2, %rax
    QPTR    %rsi, %rax
    movsd   32(%rsi), %xmm5

    movsd   %xmm4, %xmm6
    subsd   %xmm1, %xmm6
    andpd   .Labsmask(%rip), %xmm6

    movsd   %xmm5, %xmm7
    subsd   %xmm0, %xmm7
    andpd   .Labsmask(%rip), %xmm7
    movsd   .Leta(%rip), %xmm8
    maxsd   %xmm8, %xmm7
    movsd   %xmm6, %xmm11
    divsd   %xmm7, %xmm11

    movsd   %xmm3, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm6, %xmm13
    divsd   %xmm12, %xmm13

    movsd   .Lc085(%rip), %xmm14
    subsd   %xmm11, %xmm14
    mulsd   .Linv010(%rip), %xmm14
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm14

    movsd   .Lc075(%rip), %xmm2
    subsd   %xmm13, %xmm2
    mulsd   .Linv050(%rip), %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    minsd   %xmm1, %xmm2

    movsd   %xmm14, %xmm4
    maxsd   %xmm2, %xmm4

    movsd   .Lone(%rip), %xmm6
    comisd  %xmm9, %xmm10
    jae     .Lf_store
    movsd   %xmm4, %xmm6
.Lf_store:
    mov     S_FBASE(%rbp), %rdx
    mov     %r9, %rax
    add     $1, %rax
    lea     (%rdx,%rax,8), %rdx
    movsd   %xmm6, (%rdx)

    add     $1, %r9
    jmp     .Lf_loop
.Lf_done:

    /* ============ Pass 2: reconstruction, C=-1..n, 7 vars each ============ */
    mov     $-1, %r9
.Lrec_loop:
    cmp     %r12, %r9
    jg      .Lrec_done

    mov     S_FBASE(%rbp), %rdx
    mov     %r9, %rax
    add     $1, %rax
    lea     (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm0
    movsd   %xmm0, S_FC(%rbp)
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, S_OMFC(%rbp)

    mov     %r9, %r10
    sub     $2, %r10
    QPTR    %r10, %r10
    mov     %r10, S_PTR_M2(%rbp)

    mov     %r9, %r10
    sub     $1, %r10
    QPTR    %r10, %r10
    mov     %r10, S_PTR_M1(%rbp)

    mov     %r9, %r10
    QPTR    %r10, %r10
    mov     %r10, S_PTR_0(%rbp)

    mov     %r9, %r10
    add     $1, %r10
    QPTR    %r10, %r10
    mov     %r10, S_PTR_P1(%rbp)

    mov     %r9, %r10
    add     $2, %r10
    QPTR    %r10, %r10
    mov     %r10, S_PTR_P2(%rbp)

    mov     %rbx, %r10
    mov     %r9, %rax
    add     $1, %rax
    imul    $56, %rax, %rax
    add     %rax, %r10
    mov     S_QMBASE(%rbp), %r11
    add     %rax, %r11
    mov     %r10, S_DST_QP(%rbp)
    mov     %r11, S_DST_QM(%rbp)

    xor     %rax, %rax
.Lvar_loop:
    cmp     $7, %rax
    jge     .Lvar_done

    mov     S_PTR_M2(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm0
    mov     S_PTR_M1(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm1
    mov     S_PTR_0(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm2
    mov     S_PTR_P1(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm3
    mov     S_PTR_P2(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm4

    movsd   %xmm0, %xmm5
    mulsd   .Lc1_3(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, S_P1(%rbp)

    movsd   %xmm1, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm3, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, S_P2(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   .Lc1_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, S_P3(%rbp)

    movsd   %xmm0, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, S_M1(%rbp)

    movsd   %xmm1, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc1_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, S_M2(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   .Lc11_6(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc7_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   .Lc1_3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_M3(%rbp)

    movsd   %xmm0, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc13_12(%rip), %xmm6
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   .Lfour(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   .Lthree(%rip), %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_T2(%rbp)

    movsd   %xmm1, %xmm7
    subsd   %xmm2, %xmm7
    subsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc1_4(%rip), %xmm8
    addsd   %xmm8, %xmm7

    movsd   %xmm2, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc13_12(%rip), %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lthree(%rip), %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lfour(%rip), %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lc1_4(%rip), %xmm9
    addsd   %xmm9, %xmm8

    movsd   S_T2(%rbp), %xmm6
    movsd   %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .Labsmask(%rip), %xmm9

    movsd   %xmm6, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .Lone(%rip), %xmm11

    movsd   %xmm7, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm12
    divsd   %xmm10, %xmm12
    addsd   .Lone(%rip), %xmm12

    movsd   %xmm8, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm13
    divsd   %xmm10, %xmm13
    addsd   .Lone(%rip), %xmm13

    movsd   .Lg_p0(%rip), %xmm0
    mulsd   %xmm11, %xmm0
    movsd   .Lg_p1(%rip), %xmm1
    mulsd   %xmm12, %xmm1
    movsd   .Lg_p2(%rip), %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    movsd   S_P1(%rbp), %xmm4
    movsd   S_P2(%rbp), %xmm5
    movsd   S_P3(%rbp), %xmm6
    mulsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    movsd   S_FC(%rbp), %xmm7
    mulsd   %xmm7, %xmm0
    mov     S_PTR_0(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm9
    movsd   S_OMFC(%rbp), %xmm7
    movsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm0

    movsd   .Lg_m0(%rip), %xmm1
    mulsd   %xmm11, %xmm1
    movsd   .Lg_m1(%rip), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   .Lg_m2(%rip), %xmm3
    mulsd   %xmm13, %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4
    divsd   %xmm4, %xmm1
    divsd   %xmm4, %xmm2
    divsd   %xmm4, %xmm3

    movsd   S_M1(%rbp), %xmm5
    movsd   S_M2(%rbp), %xmm6
    movsd   S_M3(%rbp), %xmm7
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm2
    mulsd   %xmm7, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    movsd   S_FC(%rbp), %xmm7
    mulsd   %xmm7, %xmm1
    movsd   S_OMFC(%rbp), %xmm7
    movsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm1

    movsd   %xmm0, %xmm2
    subsd   %xmm9, %xmm2
    movsd   %xmm9, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm3, %xmm2
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm2
    ja      .Lmono_ok
    movsd   %xmm9, %xmm0
    movsd   %xmm9, %xmm1
.Lmono_ok:
    mov     S_DST_QP(%rbp), %r8
    movsd   %xmm0, (%r8,%rax,8)
    mov     S_DST_QM(%rbp), %r8
    movsd   %xmm1, (%r8,%rax,8)

    add     $1, %rax
    jmp     .Lvar_loop
.Lvar_done:
    add     $1, %r9
    jmp     .Lrec_loop
.Lrec_done:

    /* ============ Pass 3: face loop, f = 0..n ============ */
    xor     %r9, %r9
.Lface_loop:
    cmp     %r12, %r9
    jg      .Lface_done

    mov     %rbx, %r10
    mov     %r9, %rax
    imul    $56, %rax, %rax
    add     %rax, %r10

    mov     S_QMBASE(%rbp), %r11
    mov     %r9, %rax
    add     $1, %rax
    imul    $56, %rax, %rax
    add     %rax, %r11

    xor     %rcx, %rcx
.Lcopyloop:
    cmp     $7, %rcx
    jge     .Lcopydone
    movsd   (%r10,%rcx,8), %xmm0
    lea     S_VL(%rbp,%rcx,8), %r8
    movsd   %xmm0, (%r8)
    movsd   (%r11,%rcx,8), %xmm0
    lea     S_VR(%rbp,%rcx,8), %r8
    movsd   %xmm0, (%r8)
    add     $1, %rcx
    jmp     .Lcopyloop
.Lcopydone:

    movsd   S_VL(%rbp), %xmm0
    movsd   S_SMALLD(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VL(%rbp)
    movsd   S_VL+32(%rbp), %xmm0
    movsd   S_SMALLP(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VL+32(%rbp)

    movsd   S_VR(%rbp), %xmm0
    movsd   S_SMALLD(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VR(%rbp)
    movsd   S_VR+32(%rbp), %xmm0
    movsd   S_SMALLP(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VR+32(%rbp)

    mov     (%r14,%r9,8), %rax
    mov     %r9, %rdx
    add     $1, %rdx
    mov     (%r14,%rdx,8), %rcx
    or      %rcx, %rax
    mov     %rax, S_HFLAG(%rbp)

    movsd   S_TINY(%rbp), %xmm14
    xorpd   %xmm15, %xmm15
    xor     %r8, %r8

    movsd   S_VL(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk2
    comisd  %xmm14, %xmm1
    jae     .Lchk2
    mov     $1, %r8
.Lchk2:
    movsd   S_VL+32(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk3
    comisd  %xmm14, %xmm1
    jae     .Lchk3
    mov     $1, %r8
.Lchk3:
    movsd   S_VR(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk4
    comisd  %xmm14, %xmm1
    jae     .Lchk4
    mov     $1, %r8
.Lchk4:
    movsd   S_VR+32(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchkdone
    comisd  %xmm14, %xmm1
    jae     .Lchkdone
    mov     $1, %r8
.Lchkdone:

    cmp     $1, %r8
    je      .Lriemann_zero

    movsd   S_VL(%rbp), %xmm0
    movsd   S_VL+32(%rbp), %xmm1
    movsd   S_VL+40(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    movsd   %xmm3, S_T0(%rbp)

    movsd   S_VR(%rbp), %xmm0
    movsd   S_VR+32(%rbp), %xmm1
    movsd   S_VR+40(%rbp), %xmm2
    movsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm0, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm4, S_T1(%rbp)

    movsd   S_VL+8(%rbp), %xmm5
    movsd   S_T0(%rbp), %xmm6
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7
    movsd   S_VR+8(%rbp), %xmm8
    movsd   S_T1(%rbp), %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    movsd   %xmm7, %xmm11
    minsd   %xmm10, %xmm11
    movsd   %xmm11, S_T2(%rbp)

    movsd   %xmm5, %xmm12
    addsd   %xmm6, %xmm12
    movsd   %xmm8, %xmm13
    addsd   %xmm9, %xmm13
    movsd   %xmm12, %xmm14
    maxsd   %xmm13, %xmm14
    movsd   %xmm14, S_T3(%rbp)

    movsd   S_VR(%rbp), %xmm0
    movsd   S_VR+8(%rbp), %xmm1
    movsd   S_T3(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm3, %xmm4

    movsd   S_VL(%rbp), %xmm5
    movsd   S_VL+8(%rbp), %xmm6
    movsd   S_T2(%rbp), %xmm7
    movsd   %xmm7, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm6, %xmm9
    mulsd   %xmm8, %xmm9

    subsd   %xmm9, %xmm4
    movsd   S_VL+32(%rbp), %xmm10
    addsd   %xmm10, %xmm4
    movsd   S_VR+32(%rbp), %xmm11
    subsd   %xmm11, %xmm4

    movsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm5, %xmm13
    mulsd   %xmm8, %xmm13
    subsd   %xmm13, %xmm12

    movsd   %xmm4, %xmm14
    divsd   %xmm12, %xmm14
    movsd   %xmm14, S_T0(%rbp)

    movsd   %xmm14, %xmm0
    subsd   %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    mulsd   %xmm5, %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, S_T1(%rbp)

    movsd   S_VL(%rbp), %xmm0
    movsd   S_VL+8(%rbp), %xmm1
    movsd   S_VL+16(%rbp), %xmm2
    movsd   S_VL+24(%rbp), %xmm3
    movsd   S_VL+32(%rbp), %xmm4
    movsd   S_VL+48(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, S_FL(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, S_FL+8(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, S_FL+16(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_FL+24(%rbp)

    movsd   %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    addsd   %xmm5, %xmm8
    movsd   %xmm8, S_UL+32(%rbp)
    movsd   %xmm0, S_UL(%rbp)
    movsd   %xmm6, S_UL+8(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, S_UL+16(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, S_UL+24(%rbp)

    movsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, S_FL+32(%rbp)

    movsd   S_VR(%rbp), %xmm0
    movsd   S_VR+8(%rbp), %xmm1
    movsd   S_VR+16(%rbp), %xmm2
    movsd   S_VR+24(%rbp), %xmm3
    movsd   S_VR+32(%rbp), %xmm4
    movsd   S_VR+48(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, S_FR(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, S_FR+8(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, S_FR+16(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_FR+24(%rbp)

    movsd   %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    addsd   %xmm5, %xmm8
    movsd   %xmm8, S_UR+32(%rbp)
    movsd   %xmm0, S_UR(%rbp)
    movsd   %xmm6, S_UR+8(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, S_UR+16(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, S_UR+24(%rbp)

    movsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, S_FR+32(%rbp)

    movsd   S_T2(%rbp), %xmm0
    movsd   S_VL+8(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   S_T0(%rbp), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4

    movsd   S_VL(%rbp), %xmm5
    movsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, S_USL(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_USL+8(%rbp)

    movsd   S_VL+16(%rbp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    mulsd   %xmm2, %xmm9
    divsd   %xmm4, %xmm9
    movsd   %xmm9, S_USL+16(%rbp)

    movsd   S_VL+24(%rbp), %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm10, %xmm11
    mulsd   %xmm2, %xmm11
    divsd   %xmm4, %xmm11
    movsd   %xmm11, S_USL+24(%rbp)

    movsd   S_UL+32(%rbp), %xmm12
    movsd   %xmm12, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   S_T1(%rbp), %xmm14b_unused_placeholder /* invalid, fix below */
.Lignore1:
    movsd   S_T1(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm13
    movsd   S_VL+32(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   S_VL+8(%rbp), %xmm3b
