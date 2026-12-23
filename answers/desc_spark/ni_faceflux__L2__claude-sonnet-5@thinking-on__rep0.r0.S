/* ni_faceflux - x86-64 AT&T syntax implementation */
/* call-id: 555597 */

        .section .rodata
        .align 16
ABSMASK:        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
ETA:            .double 1e-99
EPS36:          .double 1e-36
C1:             .double 1.0
C085:           .double 0.85
C075:           .double 0.75
C10:            .double 10.0
C2:             .double 2.0
C3:             .double 3.0
C4:             .double 4.0
C05:            .double 0.5
C1_3:           .double 0.3333333333333333
C7_6:           .double 1.1666666666666667
C11_6:          .double 1.8333333333333333
C1_6:           .double 0.16666666666666666
C5_6:           .double 0.8333333333333334
C13_12:         .double 1.0833333333333333
C1_4:           .double 0.25
GP1:            .double 0.1
GP2:            .double 0.6
GP3:            .double 0.3
GM1:            .double 0.3
GM2:            .double 0.6
GM3:            .double 0.1

/* ---- stack frame offsets ---- */
.equ ST_TINY,        0
.equ ST_SMALLDENS,   8
.equ ST_SMALLPRES,  16
.equ ST_CVISC,      24
.equ ST_HYBRID,     32
.equ ST_FC,         40
.equ ST_QPA,        48
.equ ST_QMB,       104
.equ ST_TMPP,      160
.equ ST_TMPM,      216
.equ ST_T0,        272
.equ ST_CL,    272
.equ ST_CR,    280
.equ ST_SL,    288
.equ ST_SR,    296
.equ ST_EL,    304
.equ ST_ER,    312
.equ ST_RA,    320
.equ ST_RB,    328
.equ ST_QSTAR, 336
.equ ST_NL,    344
.equ ST_NR,    352
.equ ST_DL,    360
.equ ST_DR,    368
.equ ST_PSTAR, 376
.equ ST_ULA,   384
.equ ST_URA,   424
.equ ST_FLA,   464
.equ ST_FRA,   504
.equ ST_UXL,   544
.equ ST_UXR,   584
.equ ST_FOUT,  624
.equ FRAME_SIZE, 672

/* ======================================================================
   CALC_FLATTEN  P0, FOUT
   Computes flattening factor f_C for the cell whose base pointer is P0
   (pointer to the 7 doubles of that cell), stores result at FOUT(%rsp).
   ====================================================================== */
.macro CALC_FLATTEN P0, FOUT
        movsd   32(\P0), %xmm0          # p0
        movsd   -112+32(\P0), %xmm1     # p_m2
        movsd   -56+32(\P0), %xmm2      # p_m1
        movsd   56+32(\P0), %xmm3       # p_p1
        movsd   112+32(\P0), %xmm4      # p_p2

        movsd   %xmm3, %xmm5
        subsd   %xmm2, %xmm5
        andpd   ABSMASK(%rip), %xmm5    # dp

        movsd   %xmm4, %xmm6
        subsd   %xmm1, %xmm6
        andpd   ABSMASK(%rip), %xmm6    # |p_p2-p_m2|
        movsd   ETA(%rip), %xmm7
        maxsd   %xmm7, %xmm6            # denom

        movsd   %xmm5, %xmm8
        divsd   %xmm6, %xmm8            # bC

        movsd   40(\P0), %xmm9          # gamma0
        mulsd   %xmm0, %xmm9            # gamma0*p0
        movsd   %xmm5, %xmm10
        divsd   %xmm9, %xmm10           # Z

        movsd   C085(%rip), %xmm11
        subsd   %xmm8, %xmm11
        mulsd   C10(%rip), %xmm11
        xorpd   %xmm12, %xmm12
        maxsd   %xmm12, %xmm11
        movsd   C1(%rip), %xmm12
        minsd   %xmm12, %xmm11           # a_C

        movsd   C075(%rip), %xmm13
        subsd   %xmm10, %xmm13
        mulsd   C2(%rip), %xmm13
        movsd   C1(%rip), %xmm14
        minsd   %xmm14, %xmm13            # term2 = min(1, (0.75-Z)/0.5)

        maxsd   %xmm11, %xmm13             # candidate = max(a_C, term2)

        movsd   8(\P0), %xmm0
        movsd   56+8(\P0), %xmm1
        comisd  %xmm0, %xmm1
        jb      .LflatA_\@
        movsd   C1(%rip), %xmm13
.LflatA_\@:
        movsd   %xmm13, \FOUT(%rsp)
.endm

/* ======================================================================
   RECON_CELL  P0, FOFF, POUT, MOUT
   Computes Q+ and Q- (7 vars) for cell at P0, stores into POUT/MOUT.
   ====================================================================== */
.macro RECON_CELL P0, FOFF, POUT, MOUT
        CALC_FLATTEN \P0, \FOFF
        .irp OFF,0,8,16,24,32,40,48
        movsd   -112+\OFF(\P0), %xmm0
        movsd   -56+\OFF(\P0), %xmm1
        movsd   \OFF(\P0), %xmm2
        movsd   56+\OFF(\P0), %xmm3
        movsd   112+\OFF(\P0), %xmm4

        # beta1
        movsd   %xmm0, %xmm5
        subsd   %xmm1, %xmm5
        subsd   %xmm1, %xmm5
        addsd   %xmm2, %xmm5
        movsd   %xmm1, %xmm6
        mulsd   C4(%rip), %xmm6
        movsd   %xmm2, %xmm7
        mulsd   C3(%rip), %xmm7
        movsd   %xmm0, %xmm8
        subsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        mulsd   %xmm5, %xmm5
        mulsd   %xmm8, %xmm8
        movsd   %xmm5, %xmm9
        mulsd   C13_12(%rip), %xmm9
        movsd   %xmm8, %xmm10
        mulsd   C1_4(%rip), %xmm10
        addsd   %xmm10, %xmm9            # beta1

        # beta2
        movsd   %xmm1, %xmm5
        subsd   %xmm2, %xmm5
        subsd   %xmm2, %xmm5
        addsd   %xmm3, %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   %xmm6, %xmm6
        movsd   %xmm5, %xmm10
        mulsd   C13_12(%rip), %xmm10
        movsd   %xmm6, %xmm11
        mulsd   C1_4(%rip), %xmm11
        addsd   %xmm11, %xmm10           # beta2

        # beta3
        movsd   %xmm2, %xmm5
        subsd   %xmm3, %xmm5
        subsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C3(%rip), %xmm6
        movsd   %xmm3, %xmm7
        mulsd   C4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm5, %xmm5
        mulsd   %xmm6, %xmm6
        movsd   %xmm5, %xmm11
        mulsd   C13_12(%rip), %xmm11
        movsd   %xmm6, %xmm12
        mulsd   C1_4(%rip), %xmm12
        addsd   %xmm12, %xmm11           # beta3

        movsd   %xmm9, %xmm12
        subsd   %xmm11, %xmm12
        andpd   ABSMASK(%rip), %xmm12    # tau5

        movsd   %xmm9, %xmm13
        addsd   EPS36(%rip), %xmm13
        movsd   %xmm12, %xmm14
        divsd   %xmm13, %xmm14
        addsd   C1(%rip), %xmm14         # factor1
        movsd   %xmm14, %xmm5
        mulsd   GP1(%rip), %xmm5
        movsd   %xmm14, %xmm6
        mulsd   GM1(%rip), %xmm6

        movsd   %xmm10, %xmm13
        addsd   EPS36(%rip), %xmm13
        movsd   %xmm12, %xmm14
        divsd   %xmm13, %xmm14
        addsd   C1(%rip), %xmm14         # factor2
        movsd   %xmm14, %xmm7
        mulsd   GP2(%rip), %xmm7
        movsd   %xmm14, %xmm8
        mulsd   GM2(%rip), %xmm8

        movsd   %xmm11, %xmm13
        addsd   EPS36(%rip), %xmm13
        movsd   %xmm12, %xmm14
        divsd   %xmm13, %xmm14
        addsd   C1(%rip), %xmm14         # factor3
        movsd   %xmm14, %xmm9
        mulsd   GP3(%rip), %xmm9
        movsd   %xmm14, %xmm10
        mulsd   GM3(%rip), %xmm10

        movsd   %xmm5, %xmm11
        addsd   %xmm7, %xmm11
        addsd   %xmm9, %xmm11             # sumAlphaP
        movsd   %xmm6, %xmm12
        addsd   %xmm8, %xmm12
        addsd   %xmm10, %xmm12            # sumAlphaM

        divsd   %xmm11, %xmm5             # omegaP1
        divsd   %xmm11, %xmm7             # omegaP2
        divsd   %xmm11, %xmm9             # omegaP3
        divsd   %xmm12, %xmm6             # omegaM1
        divsd   %xmm12, %xmm8             # omegaM2
        divsd   %xmm12, %xmm10            # omegaM3

        # P1,P2,P3
        movsd   %xmm0, %xmm11
        mulsd   C1_3(%rip), %xmm11
        movsd   %xmm1, %xmm12
        mulsd   C7_6(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movsd   %xmm2, %xmm12
        mulsd   C11_6(%rip), %xmm12
        addsd   %xmm12, %xmm11            # P1

        movsd   %xmm2, %xmm13
        mulsd   C5_6(%rip), %xmm13
        movsd   %xmm1, %xmm12
        mulsd   C1_6(%rip), %xmm12
        subsd   %xmm12, %xmm13
        movsd   %xmm3, %xmm12
        mulsd   C1_3(%rip), %xmm12
        addsd   %xmm12, %xmm13             # P2

        movsd   %xmm2, %xmm14
        mulsd   C1_3(%rip), %xmm14
        movsd   %xmm3, %xmm12
        mulsd   C5_6(%rip), %xmm12
        addsd   %xmm12, %xmm14
        movsd   %xmm4, %xmm12
        mulsd   C1_6(%rip), %xmm12
        subsd   %xmm12, %xmm14              # P3

        mulsd   %xmm11, %xmm5
        mulsd   %xmm13, %xmm7
        mulsd   %xmm14, %xmm9
        addsd   %xmm7, %xmm5
        addsd   %xmm9, %xmm5                # sumP

        # M1,M2,M3
        movsd   %xmm1, %xmm11
        mulsd   C5_6(%rip), %xmm11
        movsd   %xmm0, %xmm12
        mulsd   C1_6(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movsd   %xmm2, %xmm12
        mulsd   C1_3(%rip), %xmm12
        addsd   %xmm12, %xmm11               # M1

        movsd   %xmm1, %xmm13
        mulsd   C1_3(%rip), %xmm13
        movsd   %xmm2, %xmm12
        mulsd   C5_6(%rip), %xmm12
        addsd   %xmm12, %xmm13
        movsd   %xmm3, %xmm12
        mulsd   C1_6(%rip), %xmm12
        subsd   %xmm12, %xmm13                # M2

        movsd   %xmm2, %xmm14
        mulsd   C11_6(%rip), %xmm14
        movsd   %xmm3, %xmm12
        mulsd   C7_6(%rip), %xmm12
        subsd   %xmm12, %xmm14
        movsd   %xmm4, %xmm12
        mulsd   C1_3(%rip), %xmm12
        addsd   %xmm12, %xmm14                 # M3

        mulsd   %xmm11, %xmm6
        mulsd   %xmm13, %xmm8
        mulsd   %xmm14, %xmm10
        addsd   %xmm8, %xmm6
        addsd   %xmm10, %xmm6                   # sumM

        movsd   \FOFF(%rsp), %xmm7              # fC
        movsd   C1(%rip), %xmm8
        subsd   %xmm7, %xmm8                    # 1-fC
        movsd   %xmm5, %xmm9
        mulsd   %xmm7, %xmm9                    # fC*sumP
        movsd   %xmm2, %xmm10
        mulsd   %xmm8, %xmm10
        addsd   %xmm10, %xmm9                    # qplus

        movsd   %xmm6, %xmm11
        mulsd   %xmm7, %xmm11                    # fC*sumM
        movsd   %xmm2, %xmm12
        mulsd   %xmm8, %xmm12
        addsd   %xmm12, %xmm11                    # qminus

        movsd   %xmm9, %xmm13
        subsd   %xmm2, %xmm13
        movsd   %xmm2, %xmm14
        subsd   %xmm11, %xmm14
        mulsd   %xmm14, %xmm13
        xorpd   %xmm15, %xmm15
        comisd  %xmm15, %xmm13
        ja      .Lreckeep_\@_\OFF
        movsd   %xmm2, %xmm9
        movsd   %xmm2, %xmm11
.Lreckeep_\@_\OFF:
        movsd   %xmm9, \POUT+\OFF(%rsp)
        movsd   %xmm11, \MOUT+\OFF(%rsp)
        .endr
.endm

        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME_SIZE, %rsp

        movsd   %xmm0, ST_TINY(%rsp)
        movsd   %xmm1, ST_SMALLDENS(%rsp)
        movsd   %xmm2, ST_SMALLPRES(%rsp)
        movsd   %xmm3, ST_CVISC(%rsp)
        movq    %rcx, ST_HYBRID(%rsp)

        mov     %rdi, %r15       # n
        mov     %rsi, %r12       # q
        mov     %rdx, %r13       # shock
        mov     %r8,  %r14       # flux

        xor     %rbx, %rbx       # f = 0

.Lface_loop:
        cmp     %r15, %rbx
        jg      .Lface_done

        mov     %rbx, %rax
        dec     %rax
        add     $3, %rax
        imul    $56, %rax, %rax
        add     %r12, %rax
        mov     %rax, %r10       # P0_A

        mov     %rbx, %rax
        add     $3, %rax
        imul    $56, %rax, %rax
        add     %r12, %rax
        mov     %rax, %r11       # P0_B

        RECON_CELL %r10, ST_FC, ST_TMPP, ST_TMPM
        .irp OFF,0,8,16,24,32,40,48
        movsd   ST_TMPP+\OFF(%rsp), %xmm0
        movsd   %xmm0, ST_QPA+\OFF(%rsp)
        .endr

        RECON_CELL %r11, ST_FC, ST_TMPP, ST_TMPM
        .irp OFF,0,8,16,24,32,40,48
        movsd   ST_TMPM+\OFF(%rsp), %xmm0
        movsd   %xmm0, ST_QMB+\OFF(%rsp)
        .endr

        # clamp rho,p
        movsd   ST_QPA+0(%rsp), %xmm0
        maxsd   ST_SMALLDENS(%rsp), %xmm0
        movsd   %xmm0, ST_QPA+0(%rsp)
        movsd   ST_QMB+0(%rsp), %xmm0
        maxsd   ST_SMALLDENS(%rsp), %xmm0
        movsd   %xmm0, ST_QMB+0(%rsp)
        movsd   ST_QPA+32(%rsp), %xmm0
        maxsd   ST_SMALLPRES(%rsp), %xmm0
        movsd   %xmm0, ST_QPA+32(%rsp)
        movsd   ST_QMB+32(%rsp), %xmm0
        maxsd   ST_SMALLPRES(%rsp), %xmm0
        movsd   %xmm0, ST_QMB+32(%rsp)

        # zero-flux check
        movsd   ST_TINY(%rsp), %xmm1
        movsd   ST_QPA+0(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lzeroflux
        movsd   ST_QPA+32(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lzeroflux
        movsd   ST_QMB+0(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lzeroflux
        movsd   ST_QMB+32(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lzeroflux
        jmp     .Lriemann_full

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, ST_FOUT+0(%rsp)
        movsd   %xmm0, ST_FOUT+8(%rsp)
        movsd   %xmm0, ST_FOUT+16(%rsp)
        movsd   %xmm0, ST_FOUT+24(%rsp)
        movsd   %xmm0, ST_FOUT+32(%rsp)
        jmp     .Lriemann_done

.Lriemann_full:
        movsd   ST_QPA+40(%rsp), %xmm0
        mulsd   ST_QPA+32(%rsp), %xmm0
        divsd   ST_QPA+0(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm1
        movsd   %xmm1, ST_CL(%rsp)

        movsd   ST_QMB+40(%rsp), %xmm0
        mulsd   ST_QMB+32(%rsp), %xmm0
        divsd   ST_QMB+0(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm1
        movsd   %xmm1, ST_CR(%rsp)

        movsd   ST_QPA+8(%rsp), %xmm0
        subsd   ST_CL(%rsp), %xmm0
        movsd   ST_QMB+8(%rsp), %xmm1
        subsd   ST_CR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, ST_SL(%rsp)

        movsd   ST_QPA+8(%rsp), %xmm0
        addsd   ST_CL(%rsp), %xmm0
        movsd   ST_QMB+8(%rsp), %xmm1
        addsd   ST_CR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, ST_SR(%rsp)

        movsd   ST_QPA+8(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   ST_QPA+16(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   ST_QPA+24(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   ST_QPA+0(%rsp), %xmm0
        mulsd   C05(%rip), %xmm0
        addsd   ST_QPA+48(%rsp), %xmm0
        movsd   %xmm0, ST_EL(%rsp)

        movsd   ST_QMB+8(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   ST_QMB+16(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   ST_QMB+24(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   ST_QMB+0(%rsp), %xmm0
        mulsd   C05(%rip), %xmm0
        addsd   ST_QMB+48(%rsp), %xmm0
        movsd   %xmm0, ST_ER(%rsp)

        movsd   ST_QPA+0(%rsp), %xmm0
        movsd   %xmm0, ST_ULA+0(%rsp)
        movsd   ST_QPA+8(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_ULA+8(%rsp)
        movsd   ST_QPA+16(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_ULA+16(%rsp)
        movsd   ST_QPA+24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_ULA+24(%rsp)
        movsd   ST_EL(%rsp), %xmm1
        movsd   %xmm1, ST_ULA+32(%rsp)

        movsd   ST_QMB+0(%rsp), %xmm0
        movsd   %xmm0, ST_URA+0(%rsp)
        movsd   ST_QMB+8(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_URA+8(%rsp)
        movsd   ST_QMB+16(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_URA+16(%rsp)
        movsd   ST_QMB+24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_URA+24(%rsp)
        movsd   ST_ER(%rsp), %xmm1
        movsd   %xmm1, ST_URA+32(%rsp)

        movsd   ST_ULA+8(%rsp), %xmm0
        movsd   %xmm0, ST_FLA+0(%rsp)
        movsd   ST_QPA+8(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   ST_QPA+32(%rsp), %xmm1
        movsd   %xmm1, ST_FLA+8(%rsp)
        movsd   ST_ULA+16(%rsp), %xmm1
        movsd   ST_QPA+8(%rsp), %xmm2
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FLA+16(%rsp)
        movsd   ST_ULA+24(%rsp), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FLA+24(%rsp)
        movsd   ST_EL(%rsp), %xmm1
        addsd   ST_QPA+32(%rsp), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FLA+32(%rsp)

        movsd   ST_URA+8(%rsp), %xmm0
        movsd   %xmm0, ST_FRA+0(%rsp)
        movsd   ST_QMB+8(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   ST_QMB+32(%rsp), %xmm1
        movsd   %xmm1, ST_FRA+8(%rsp)
        movsd   ST_URA+16(%rsp), %xmm1
        movsd   ST_QMB+8(%rsp), %xmm2
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FRA+16(%rsp)
        movsd   ST_URA+24(%rsp), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FRA+24(%rsp)
        movsd   ST_ER(%rsp), %xmm1
        addsd   ST_QMB+32(%rsp), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, ST_FRA+32(%rsp)

        movsd   ST_SR(%rsp), %xmm0
        subsd   ST_QMB+8(%rsp), %xmm0
        mulsd   ST_QMB+0(%rsp), %xmm0
        movsd   %xmm0, ST_RA(%rsp)

        movsd   ST_SL(%rsp), %xmm0
        subsd   ST_QPA+8(%rsp), %xmm0
        mulsd   ST_QPA+0(%rsp), %xmm0
        movsd   %xmm0, ST_RB(%rsp)

        movsd   ST_QMB+8(%rsp), %xmm0
        mulsd   ST_RA(%rsp), %xmm0
        movsd   ST_QPA+8(%rsp), %xmm1
        mulsd   ST_RB(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        addsd   ST_QPA+32(%rsp), %xmm0
        subsd   ST_QMB+32(%rsp), %xmm0
        movsd   ST_RA(%rsp), %xmm1
        subsd   ST_RB(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, ST_QSTAR(%rsp)

        movsd   ST_SL(%rsp), %xmm0
        subsd   ST_QPA+8(%rsp), %xmm0
        movsd   %xmm0, ST_NL(%rsp)
        movsd   ST_SR(%rsp), %xmm0
        subsd   ST_QMB+8(%rsp), %xmm0
        movsd   %xmm0, ST_NR(%rsp)

        movsd   ST_SL(%rsp), %xmm0
        subsd   ST_QSTAR(%rsp), %xmm0
        movsd   %xmm0, ST_DL(%rsp)
        movsd   ST_SR(%rsp), %xmm0
        subsd   ST_QSTAR(%rsp), %xmm0
        movsd   %xmm0, ST_DR(%rsp)

        movsd   ST_QSTAR(%rsp), %xmm0
        subsd   ST_QPA+8(%rsp), %xmm0
        mulsd   ST_NL(%rsp), %xmm0
        mulsd   ST_QPA+0(%rsp), %xmm0
        addsd   ST_QPA+32(%rsp), %xmm0
        movsd   %xmm0, ST_PSTAR(%rsp)

        movsd   ST_QPA+0(%rsp), %xmm0
        mulsd   ST_NL(%rsp), %xmm0
        divsd   ST_DL(%rsp), %xmm0
        movsd   %xmm0, ST_UXL+0(%rsp)
        movsd   ST_QSTAR(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXL+8(%rsp)
        movsd   ST_QPA+16(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXL+16(%rsp)
        movsd   ST_QPA+24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXL+24(%rsp)
        movsd   ST_EL(%rsp), %xmm1
        mulsd   ST_NL(%rsp), %xmm1
        movsd   ST_PSTAR(%rsp), %xmm2
        mulsd   ST_QSTAR(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   ST_QPA+32(%rsp), %xmm2
        mulsd   ST_QPA+8(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   ST_DL(%rsp), %xmm1
        movsd   %xmm1, ST_UXL+32(%rsp)

        movsd   ST_QMB+0(%rsp), %xmm0
        mulsd   ST_NR(%rsp), %xmm0
        divsd   ST_DR(%rsp), %xmm0
        movsd   %xmm0, ST_UXR+0(%rsp)
        movsd   ST_QSTAR(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXR+8(%rsp)
        movsd   ST_QMB+16(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXR+16(%rsp)
        movsd   ST_QMB+24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, ST_UXR+24(%rsp)
        movsd   ST_ER(%rsp), %xmm1
        mulsd   ST_NR(%rsp), %xmm1
        movsd   ST_PSTAR(%rsp), %xmm2
        mulsd   ST_QSTAR(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   ST_QMB+32(%rsp), %xmm2
        mulsd   ST_QMB+8(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   ST_DR(%rsp), %xmm1
        movsd   %xmm1, ST_UXR+32(%rsp)

        movq    ST_HYBRID(%rsp), %rax
        test    %rax, %rax
        jz      .Lstandard
        mov     (%r13,%rbx,8), %rcx
        mov     8(%r13,%rbx,8), %rdx
        or      %rdx, %rcx
        jz      .Lstandard

        # hybrid && H branch
        movsd   ST_SL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .Lshock_FL
        movsd   ST_SR(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lshock_FR
        movsd   ST_SR(%rsp), %xmm2
        movsd   ST_SL(%rsp), %xmm3
        movsd   %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        .irp I,0,8,16,24,32
        movsd   ST_FLA+\I(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   ST_FRA+\I(%rsp), %xmm1
        mulsd   %xmm3, %xmm1
        subsd   %xmm1, %xmm0
        movsd   ST_URA+\I(%rsp), %xmm5
        subsd   ST_ULA+\I(%rsp), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm5
        addsd   %xmm5, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done
.Lshock_FL:
        .irp I,0,8,16,24,32
        movsd   ST_FLA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done
.Lshock_FR:
        .irp I,0,8,16,24,32
        movsd   ST_FRA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done

.Lstandard:
        movsd   ST_SL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lstd_FL
        movsd   ST_QSTAR(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lstd_FLstar
        movsd   ST_SR(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Lstd_FRstar
        .irp I,0,8,16,24,32
        movsd   ST_FRA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done
.Lstd_FL:
        .irp I,0,8,16,24,32
        movsd   ST_FLA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done
.Lstd_FLstar:
        movsd   ST_SL(%rsp), %xmm7
        .irp I,0,8,16,24,32
        movsd   ST_UXL+\I(%rsp), %xmm0
        subsd   ST_ULA+\I(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   ST_FLA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr
        jmp     .Lriemann_done
.Lstd_FRstar:
        movsd   ST_SR(%rsp), %xmm7
        .irp I,0,8,16,24,32
        movsd   ST_UXR+\I(%rsp), %xmm0
        subsd   ST_URA+\I(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   ST_FRA+\I(%rsp), %xmm0
        movsd   %xmm0, ST_FOUT+\I(%rsp)
        .endr

.Lriemann_done:
        movsd   (%r10), %xmm0
        movsd   8(%r10), %xmm1
        movsd   16(%r10), %xmm2
        movsd   24(%r10), %xmm3
        movsd   48(%r10), %xmm4

        movsd   (%r11), %xmm5
        movsd   8(%r11), %xmm6
        movsd   16(%r11), %xmm7
        movsd   24(%r11), %xmm8
        movsd   48(%r11), %xmm9

        movsd   %xmm1, %xmm10
        subsd   %xmm6, %xmm10
        xorpd   %xmm11, %xmm11
        maxsd   %xmm11, %xmm10
        mulsd   ST_CVISC(%rsp), %xmm10     # nu

        movsd   %xmm1, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm2, %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        movsd   %xmm3, %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm0, %xmm12
        mulsd   C05(%rip), %xmm12
        addsd   %xmm4, %xmm12               # EvA

        movsd   %xmm6, %xmm13
        mulsd   %xmm6, %xmm13
        movsd   %xmm7, %xmm14
        mulsd   %xmm7, %xmm14
        addsd   %xmm14, %xmm13
        movsd   %xmm8, %xmm14
        mulsd   %xmm8, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm5, %xmm13
        mulsd   C05(%rip), %xmm13
        addsd   %xmm9, %xmm13                # EvB

        mov     %rbx, %rax
        imul    $40, %rax, %rax
        add     %r14, %rax

        movsd   %xmm0, %xmm14
        subsd   %xmm5, %xmm14
        mulsd   %xmm10, %xmm14
        addsd   ST_FOUT+0(%rsp), %xmm14
        movsd   %xmm14, (%rax)

        movsd   %xmm0, %xmm14
        mulsd   %xmm1, %xmm14
        movsd   %xmm5, %xmm15
        mulsd   %xmm6, %xmm15
        subsd   %xmm15, %xmm14
        mulsd   %xmm10, %xmm14
        addsd   ST_FOUT+8(%rsp), %xmm14
        movsd   %xmm14, 8(%rax)

        movsd   ST_FOUT+16(%rsp), %xmm14
        movsd   %xmm14, 16(%rax)

        movsd   ST_FOUT+24(%rsp), %xmm14
        movsd   %xmm14, 24(%rax)

        movsd   %xmm12, %xmm14
        subsd   %xmm13, %xmm14
        mulsd   %xmm10, %xmm14
        addsd   ST_FOUT+32(%rsp), %xmm14
        movsd   %xmm14, 32(%rax)

        inc     %rbx
        jmp     .Lface_loop

.Lface_done:
        add     $FRAME_SIZE, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size ni_faceflux, .-ni_faceflux
