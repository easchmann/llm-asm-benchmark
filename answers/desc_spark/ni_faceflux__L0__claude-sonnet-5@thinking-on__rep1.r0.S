/* ni_faceflux - x86-64 AT&T syntax, SSE2 scalar double arithmetic */

        .section .rodata
        .balign 8
c2_0:     .double 2.0
c3_0:     .double 3.0
c4_0:     .double 4.0
c5_0:     .double 5.0
c6_0:     .double 6.0
c7_0:     .double 7.0
c11_0:    .double 11.0
c13_12:   .double 1.0833333333333333
c0_25:    .double 0.25
c1_0:     .double 1.0
c0_5:     .double 0.5
c0_1:     .double 0.1
c0_3:     .double 0.3
c0_6:     .double 0.6
c1em36:   .double 1e-36
c1em99:   .double 1e-99
c0_85:    .double 0.85
c0_75:    .double 0.75
        .balign 16
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
          .quad 0x7FFFFFFFFFFFFFFF

        /* local frame offsets (relative to %rsp) */
        .equ B1,     0
        .equ B2,     8
        .equ B3,     16
        .equ TAU,    24
        .equ W1,     32
        .equ W2,     40
        .equ W3,     48
        .equ SUM,    56
        .equ UP,     64
        .equ UM,     72
        .equ QM,     80
        .equ QP,     136
        .equ PREVP,  192
        .equ UL,     248
        .equ UR,     288
        .equ FL,     328
        .equ FR,     368
        .equ US,     408
        .equ HYBRID, 448

        .equ AL,      B1
        .equ AR,      B2
        .equ SL,      B3
        .equ SR,      TAU
        .equ LM,      W1
        .equ RM,      W2
        .equ CONTACT, W3
        .equ PSTAR,   SUM

        .equ FRAMESZ, 464

/* ---- macros ---- */

.macro CONS qbase, qoff, ubase, uoff
        movsd   \qoff(\qbase), %xmm0
        movsd   %xmm0, \uoff(\ubase)
        movsd   \qoff+8(\qbase), %xmm1
        movsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, \uoff+8(\ubase)
        movsd   \qoff+16(\qbase), %xmm1
        movsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, \uoff+16(\ubase)
        movsd   \qoff+24(\qbase), %xmm1
        movsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, \uoff+24(\ubase)
        movsd   \qoff+8(\qbase), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   \qoff+16(\qbase), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   \qoff+24(\qbase), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm0
        mulsd   c0_5(%rip), %xmm0
        movsd   \qoff+48(\qbase), %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, \uoff+32(\ubase)
.endm

.macro PHYS qbase, qoff, ubase, uoff, fbase, foff
        movsd   \qoff+8(\qbase), %xmm0
        movsd   \uoff(\ubase), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \foff(\fbase)
        movsd   \uoff+8(\ubase), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   \qoff+32(\qbase), %xmm1
        movsd   %xmm1, \foff+8(\fbase)
        movsd   \uoff+16(\ubase), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \foff+16(\fbase)
        movsd   \uoff+24(\ubase), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \foff+24(\fbase)
        movsd   \uoff+32(\ubase), %xmm1
        addsd   \qoff+32(\qbase), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \foff+32(\fbase)
.endm

.macro STAR qoff, uoff, boundoff, contactoff, pstaroff, usoff
        movsd   \boundoff(%rsp), %xmm0
        subsd   \qoff+8(%rsp), %xmm0
        movsd   \boundoff(%rsp), %xmm1
        subsd   \contactoff(%rsp), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   \qoff(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, \usoff(%rsp)
        movsd   %xmm3, %xmm4
        mulsd   \contactoff(%rsp), %xmm4
        movsd   %xmm4, \usoff+8(%rsp)
        movsd   \uoff+16(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, \usoff+16(%rsp)
        movsd   \uoff+24(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, \usoff+24(%rsp)
        movsd   \uoff+32(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   \pstaroff(%rsp), %xmm4
        mulsd   \contactoff(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   \qoff+32(%rsp), %xmm4
        mulsd   \qoff+8(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, \usoff+32(%rsp)
.endm

.macro COPY5 sbase, soff, dbase, doff
        movsd   \soff(\sbase), %xmm0
        movsd   %xmm0, \doff(\dbase)
        movsd   \soff+8(\sbase), %xmm0
        movsd   %xmm0, \doff+8(\dbase)
        movsd   \soff+16(\sbase), %xmm0
        movsd   %xmm0, \doff+16(\dbase)
        movsd   \soff+24(\sbase), %xmm0
        movsd   %xmm0, \doff+24(\dbase)
        movsd   \soff+32(\sbase), %xmm0
        movsd   %xmm0, \doff+32(\dbase)
.endm

.macro COPY7 sbase, soff, dbase, doff
        movsd   \soff(\sbase), %xmm0
        movsd   %xmm0, \doff(\dbase)
        movsd   \soff+8(\sbase), %xmm0
        movsd   %xmm0, \doff+8(\dbase)
        movsd   \soff+16(\sbase), %xmm0
        movsd   %xmm0, \doff+16(\dbase)
        movsd   \soff+24(\sbase), %xmm0
        movsd   %xmm0, \doff+24(\dbase)
        movsd   \soff+32(\sbase), %xmm0
        movsd   %xmm0, \doff+32(\dbase)
        movsd   \soff+40(\sbase), %xmm0
        movsd   %xmm0, \doff+40(\dbase)
        movsd   \soff+48(\sbase), %xmm0
        movsd   %xmm0, \doff+48(\dbase)
.endm

.macro HLLBLEND voff
        movsd   FL+\voff(%rsp), %xmm5
        mulsd   SR(%rsp), %xmm5
        movsd   FR+\voff(%rsp), %xmm6
        mulsd   SL(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   UR+\voff(%rsp), %xmm6
        subsd   UL+\voff(%rsp), %xmm6
        movsd   SR(%rsp), %xmm7
        mulsd   SL(%rsp), %xmm7
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, \voff(%r9)
.endm

.macro GODCOMBINE foff, uoff, boundoff, voff
        movsd   US+\voff(%rsp), %xmm0
        subsd   \uoff+\voff(%rsp), %xmm0
        mulsd   \boundoff(%rsp), %xmm0
        addsd   \foff+\voff(%rsp), %xmm0
        movsd   %xmm0, \voff(%r9)
.endm

.macro VISCADD voff
        movsd   UL+\voff(%rsp), %xmm2
        subsd   UR+\voff(%rsp), %xmm2
        mulsd   LM(%rsp), %xmm2
        addsd   \voff(%r9), %xmm2
        movsd   %xmm2, \voff(%r9)
.endm

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAMESZ, %rsp

        mov     %rdi, %r14
        lea     168(%rsi), %rbx
        mov     %rdx, %r13
        mov     %r8, %r12
        mov     %rcx, HYBRID(%rsp)

        movsd   %xmm0, %xmm13
        movsd   %xmm1, %xmm14
        movsd   %xmm2, %xmm15
        movsd   %xmm3, %xmm12

        mov     $-1, %r15

.Lloop_c:
        cmp     %r14, %r15
        jg      .Lloop_end

        imul    $56, %r15, %rax
        mov     %rbx, %r10
        add     %rax, %r10

        /* ---- flattening ---- */
        movsd   88(%r10), %xmm0
        subsd   -24(%r10), %xmm0
        andpd   abs_mask(%rip), %xmm0
        movsd   144(%r10), %xmm1
        subsd   -80(%r10), %xmm1
        andpd   abs_mask(%rip), %xmm1
        movsd   c1em99(%rip), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm0, %xmm3
        divsd   %xmm2, %xmm3
        movsd   40(%r10), %xmm4
        mulsd   32(%r10), %xmm4
        movsd   %xmm0, %xmm5
        divsd   %xmm4, %xmm5
        movsd   c0_85(%rip), %xmm6
        subsd   %xmm3, %xmm6
        divsd   c0_1(%rip), %xmm6
        movsd   c1_0(%rip), %xmm7
        minsd   %xmm7, %xmm6
        pxor    %xmm7, %xmm7
        maxsd   %xmm7, %xmm6

        movsd   c1_0(%rip), %xmm9
        movsd   64(%r10), %xmm8
        comisd  8(%r10), %xmm8
        jae     .Lflat_skip
        movsd   c0_75(%rip), %xmm10
        subsd   %xmm5, %xmm10
        divsd   c0_5(%rip), %xmm10
        movsd   c1_0(%rip), %xmm7
        minsd   %xmm7, %xmm10
        maxsd   %xmm10, %xmm6
        movsd   %xmm6, %xmm9
.Lflat_skip:
        movsd   c1_0(%rip), %xmm7
        minsd   %xmm7, %xmm9
        movsd   %xmm9, %xmm11

        /* ---- reconstruct, v = 0..6 ---- */
        xor     %ecx, %ecx
.Lv_loop:
        movsd   -112(%r10,%rcx,8), %xmm0
        subsd   -56(%r10,%rcx,8), %xmm0
        subsd   -56(%r10,%rcx,8), %xmm0
        addsd   (%r10,%rcx,8), %xmm0
        movsd   -112(%r10,%rcx,8), %xmm1
        movsd   -56(%r10,%rcx,8), %xmm2
        mulsd   c4_0(%rip), %xmm2
        subsd   %xmm2, %xmm1
        movsd   (%r10,%rcx,8), %xmm2
        mulsd   c3_0(%rip), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm0
        mulsd   c13_12(%rip), %xmm0
        mulsd   %xmm1, %xmm1
        mulsd   c0_25(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B1(%rsp)

        movsd   -56(%r10,%rcx,8), %xmm0
        subsd   (%r10,%rcx,8), %xmm0
        subsd   (%r10,%rcx,8), %xmm0
        addsd   56(%r10,%rcx,8), %xmm0
        movsd   -56(%r10,%rcx,8), %xmm1
        subsd   56(%r10,%rcx,8), %xmm1
        mulsd   %xmm0, %xmm0
        mulsd   c13_12(%rip), %xmm0
        mulsd   %xmm1, %xmm1
        mulsd   c0_25(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B2(%rsp)

        movsd   (%r10,%rcx,8), %xmm0
        subsd   56(%r10,%rcx,8), %xmm0
        subsd   56(%r10,%rcx,8), %xmm0
        addsd   112(%r10,%rcx,8), %xmm0
        movsd   (%r10,%rcx,8), %xmm1
        mulsd   c3_0(%rip), %xmm1
        movsd   56(%r10,%rcx,8), %xmm2
        mulsd   c4_0(%rip), %xmm2
        subsd   %xmm2, %xmm1
        movsd   112(%r10,%rcx,8), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm0
        mulsd   c13_12(%rip), %xmm0
        mulsd   %xmm1, %xmm1
        mulsd   c0_25(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B3(%rsp)

        movsd   B1(%rsp), %xmm0
        subsd   B3(%rsp), %xmm0
        andpd   abs_mask(%rip), %xmm0
        movsd   %xmm0, TAU(%rsp)

        movsd   B1(%rsp), %xmm0
        addsd   c1em36(%rip), %xmm0
        movsd   TAU(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   c1_0(%rip), %xmm1
        movsd   %xmm1, B1(%rsp)

        movsd   B2(%rsp), %xmm0
        addsd   c1em36(%rip), %xmm0
        movsd   TAU(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   c1_0(%rip), %xmm1
        movsd   %xmm1, B2(%rsp)

        movsd   B3(%rsp), %xmm0
        addsd   c1em36(%rip), %xmm0
        movsd   TAU(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   c1_0(%rip), %xmm1
        movsd   %xmm1, B3(%rsp)

        movsd   B1(%rsp), %xmm0
        mulsd   c0_1(%rip), %xmm0
        movsd   %xmm0, W1(%rsp)
        movsd   B2(%rsp), %xmm0
        mulsd   c0_6(%rip), %xmm0
        movsd   %xmm0, W2(%rsp)
        movsd   B3(%rsp), %xmm0
        mulsd   c0_3(%rip), %xmm0
        movsd   %xmm0, W3(%rsp)
        movsd   W1(%rsp), %xmm0
        addsd   W2(%rsp), %xmm0
        addsd   W3(%rsp), %xmm0
        movsd   %xmm0, SUM(%rsp)

        movsd   -112(%r10,%rcx,8), %xmm0
        mulsd   c2_0(%rip), %xmm0
        movsd   -56(%r10,%rcx,8), %xmm1
        mulsd   c7_0(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   (%r10,%rcx,8), %xmm1
        mulsd   c11_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W1(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, UP(%rsp)

        movsd   (%r10,%rcx,8), %xmm0
        mulsd   c5_0(%rip), %xmm0
        movsd   56(%r10,%rcx,8), %xmm1
        mulsd   c2_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   -56(%r10,%rcx,8), %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W2(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   UP(%rsp), %xmm0
        movsd   %xmm0, UP(%rsp)

        movsd   (%r10,%rcx,8), %xmm0
        mulsd   c2_0(%rip), %xmm0
        movsd   56(%r10,%rcx,8), %xmm1
        mulsd   c5_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   112(%r10,%rcx,8), %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W3(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   UP(%rsp), %xmm0
        movsd   %xmm0, UP(%rsp)

        movsd   B1(%rsp), %xmm0
        mulsd   c0_3(%rip), %xmm0
        movsd   %xmm0, W1(%rsp)
        movsd   B2(%rsp), %xmm0
        mulsd   c0_6(%rip), %xmm0
        movsd   %xmm0, W2(%rsp)
        movsd   B3(%rsp), %xmm0
        mulsd   c0_1(%rip), %xmm0
        movsd   %xmm0, W3(%rsp)
        movsd   W1(%rsp), %xmm0
        addsd   W2(%rsp), %xmm0
        addsd   W3(%rsp), %xmm0
        movsd   %xmm0, SUM(%rsp)

        movsd   -56(%r10,%rcx,8), %xmm0
        mulsd   c5_0(%rip), %xmm0
        movsd   (%r10,%rcx,8), %xmm1
        mulsd   c2_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   -112(%r10,%rcx,8), %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W1(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, UM(%rsp)

        movsd   -56(%r10,%rcx,8), %xmm0
        mulsd   c2_0(%rip), %xmm0
        movsd   (%r10,%rcx,8), %xmm1
        mulsd   c5_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   56(%r10,%rcx,8), %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W2(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   UM(%rsp), %xmm0
        movsd   %xmm0, UM(%rsp)

        movsd   (%r10,%rcx,8), %xmm0
        mulsd   c11_0(%rip), %xmm0
        movsd   56(%r10,%rcx,8), %xmm1
        mulsd   c7_0(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   112(%r10,%rcx,8), %xmm1
        mulsd   c2_0(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   c6_0(%rip), %xmm0
        movsd   W3(%rsp), %xmm1
        divsd   SUM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   UM(%rsp), %xmm0
        movsd   %xmm0, UM(%rsp)

        movsd   c1_0(%rip), %xmm0
        subsd   %xmm11, %xmm0
        movsd   UM(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        movsd   (%r10,%rcx,8), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, UM(%rsp)

        movsd   UP(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        movsd   (%r10,%rcx,8), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, UP(%rsp)

        movsd   UP(%rsp), %xmm0
        subsd   (%r10,%rcx,8), %xmm0
        movsd   (%r10,%rcx,8), %xmm1
        subsd   UM(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jbe     .Lrecon_reset
        jmp     .Lrecon_store
.Lrecon_reset:
        movsd   (%r10,%rcx,8), %xmm0
        movsd   %xmm0, UM(%rsp)
        movsd   %xmm0, UP(%rsp)
.Lrecon_store:
        movsd   UM(%rsp), %xmm0
        movsd   %xmm0, QM(%rsp,%rcx,8)
        movsd   UP(%rsp), %xmm0
        movsd   %xmm0, QP(%rsp,%rcx,8)

        inc     %rcx
        cmp     $7, %rcx
        jl      .Lv_loop

        movsd   QM(%rsp), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, QM(%rsp)
        movsd   QM+32(%rsp), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, QM+32(%rsp)
        movsd   QP(%rsp), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, QP(%rsp)
        movsd   QP+32(%rsp), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, QP+32(%rsp)

        cmp     $0, %r15
        jl      .Lskip_face

        imul    $40, %r15, %rax
        add     %r12, %rax
        mov     %rax, %r9

        xor     %r8d, %r8d
        mov     HYBRID(%rsp), %rax
        test    %rax, %rax
        jz      .Lhll_set
        imul    $8, %r15, %rax
        add     %r13, %rax
        mov     (%rax), %rdx
        test    %rdx, %rdx
        jnz     .Lhll_yes
        mov     8(%rax), %rdx
        test    %rdx, %rdx
        jnz     .Lhll_yes
        jmp     .Lhll_set
.Lhll_yes:
        mov     $1, %r8d
.Lhll_set:

        movsd   PREVP(%rsp), %xmm0
        minsd   QM(%rsp), %xmm0
        minsd   PREVP+32(%rsp), %xmm0
        minsd   QM+32(%rsp), %xmm0
        comisd  %xmm13, %xmm0
        jb      .Lriemann_zero
        jmp     .Lriemann_compute
.Lriemann_zero:
        pxor    %xmm0, %xmm0
        movsd   %xmm0, 0(%r9)
        movsd   %xmm0, 8(%r9)
        movsd   %xmm0, 16(%r9)
        movsd   %xmm0, 24(%r9)
        movsd   %xmm0, 32(%r9)
        jmp     .Lafter_riemann
.Lriemann_compute:
        movsd   PREVP+40(%rsp), %xmm0
        mulsd   PREVP+32(%rsp), %xmm0
        divsd   PREVP(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, AL(%rsp)

        movsd   QM+40(%rsp), %xmm0
        mulsd   QM+32(%rsp), %xmm0
        divsd   QM(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, AR(%rsp)

        movsd   PREVP+8(%rsp), %xmm0
        subsd   AL(%rsp), %xmm0
        movsd   QM+8(%rsp), %xmm1
        subsd   AR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SL(%rsp)

        movsd   PREVP+8(%rsp), %xmm0
        addsd   AL(%rsp), %xmm0
        movsd   QM+8(%rsp), %xmm1
        addsd   AR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SR(%rsp)

        CONS    %rsp, PREVP, %rsp, UL
        CONS    %rsp, QM, %rsp, UR
        PHYS    %rsp, PREVP, %rsp, UL, %rsp, FL
        PHYS    %rsp, QM, %rsp, UR, %rsp, FR

        cmp     $0, %r8
        jne     .Ldo_hll
        jmp     .Ldo_godunov

.Ldo_hll:
        pxor    %xmm2, %xmm2
        movsd   SL(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        ja      .Lhll_left
        movsd   SR(%rsp), %xmm1
        comisd  %xmm2, %xmm1
        jb      .Lhll_right
        movsd   SR(%rsp), %xmm4
        subsd   SL(%rsp), %xmm4
        HLLBLEND 0
        HLLBLEND 8
        HLLBLEND 16
        HLLBLEND 24
        HLLBLEND 32
        jmp     .Lafter_riemann
.Lhll_left:
        COPY5   %rsp, FL, %r9, 0
        jmp     .Lafter_riemann
.Lhll_right:
        COPY5   %rsp, FR, %r9, 0
        jmp     .Lafter_riemann

.Ldo_godunov:
        pxor    %xmm2, %xmm2
        movsd   SL(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jae     .Lgod_left
        movsd   SR(%rsp), %xmm1
        comisd  %xmm2, %xmm1
        jb      .Lgod_right

        movsd   SL(%rsp), %xmm0
        subsd   PREVP+8(%rsp), %xmm0
        mulsd   PREVP(%rsp), %xmm0
        movsd   %xmm0, LM(%rsp)

        movsd   SR(%rsp), %xmm1
        subsd   QM+8(%rsp), %xmm1
        mulsd   QM(%rsp), %xmm1
        movsd   %xmm1, RM(%rsp)

        movsd   RM(%rsp), %xmm2
        mulsd   QM+8(%rsp), %xmm2
        movsd   LM(%rsp), %xmm3
        mulsd   PREVP+8(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   PREVP+32(%rsp), %xmm2
        subsd   QM+32(%rsp), %xmm2
        movsd   RM(%rsp), %xmm3
        subsd   LM(%rsp), %xmm3
        divsd   %xmm3, %xmm2
        movsd   %xmm2, CONTACT(%rsp)

        movsd   CONTACT(%rsp), %xmm0
        subsd   PREVP+8(%rsp), %xmm0
        mulsd   LM(%rsp), %xmm0
        addsd   PREVP+32(%rsp), %xmm0
        movsd   %xmm0, PSTAR(%rsp)

        pxor    %xmm1, %xmm1
        movsd   CONTACT(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lgod_leftstar

        STAR    QM, UR, SR, CONTACT, PSTAR, US
        GODCOMBINE FR, UR, SR, 0
        GODCOMBINE FR, UR, SR, 8
        GODCOMBINE FR, UR, SR, 16
        GODCOMBINE FR, UR, SR, 24
        GODCOMBINE FR, UR, SR, 32
        jmp     .Lafter_riemann

.Lgod_leftstar:
        STAR    PREVP, UL, SL, CONTACT, PSTAR, US
        GODCOMBINE FL, UL, SL, 0
        GODCOMBINE FL, UL, SL, 8
        GODCOMBINE FL, UL, SL, 16
        GODCOMBINE FL, UL, SL, 24
        GODCOMBINE FL, UL, SL, 32
        jmp     .Lafter_riemann

.Lgod_left:
        COPY5   %rsp, FL, %r9, 0
        jmp     .Lafter_riemann
.Lgod_right:
        COPY5   %rsp, FR, %r9, 0
        jmp     .Lafter_riemann

.Lafter_riemann:
        pxor    %xmm0, %xmm0
        comisd  %xmm0, %xmm12
        je      .Lskip_face

        mov     %r10, %rax
        sub     $56, %rax
        movsd   8(%rax), %xmm0
        subsd   8(%r10), %xmm0
        pxor    %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   %xmm12, %xmm0
        movsd   %xmm0, LM(%rsp)

        CONS    %rax, 0, %rsp, UL
        CONS    %r10, 0, %rsp, UR

        VISCADD 0
        VISCADD 8
        VISCADD 16
        VISCADD 24
        VISCADD 32

.Lskip_face:
        COPY7   %rsp, QP, %rsp, PREVP

        inc     %r15
        jmp     .Lloop_c

.Lloop_end:
        add     $FRAMESZ, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
