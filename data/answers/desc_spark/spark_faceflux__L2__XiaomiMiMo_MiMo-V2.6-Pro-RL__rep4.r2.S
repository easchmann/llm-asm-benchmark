/*
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  System V AMD64:
 *      rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *      xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
 *      xmm3 = cvisc, r8 = flux
 *
 *  q[7*(i+4) + v] : 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eps
 *  shock[i+1]     : flag of cell i,  i = -1 .. n
 *  flux[5*f + v]  : component v of the flux of face f, f = 0 .. n
 */

/* ---------------- stack frame layout ---------------- */
        .equ    SLOT_N,      0
        .equ    SLOT_Q,      8
        .equ    SLOT_SH,     16
        .equ    SLOT_HY,     24
        .equ    SLOT_TINY,   32
        .equ    SLOT_SD,     40
        .equ    SLOT_SP,     48
        .equ    SLOT_CV,     56
        .equ    SLOT_FT0,    64
        .equ    SLOT_FT1,    72
        .equ    SLOT_FT2,    80
        .equ    SLOT_FT3,    88
        .equ    SLOT_FA,     96
        .equ    SLOT_FB,     104
        .equ    SLOT_L,      112
        .equ    SLOT_R,      168
        .equ    SLOT_S,      224
        .equ    SLOT_ULL,    280
        .equ    SLOT_URR,    320
        .equ    SLOT_UFL,    360
        .equ    SLOT_UFR,    400
        .equ    SLOT_USL,    440
        .equ    SLOT_USR,    480
        .equ    SLOT_RES,    520
        .equ    SLOT_SL,     560
        .equ    SLOT_SR,     568
        .equ    SLOT_QS,     576
        .equ    SLOT_PS,     584
        .equ    SLOT_NL,     592
        .equ    SLOT_NR,     600
        .equ    SLOT_DL,     608
        .equ    SLOT_DR,     616
        .equ    SLOT_C1312,  624
        .equ    SLOT_C13,    632
        .equ    SLOT_C76,    640
        .equ    SLOT_C116,   648
        .equ    SLOT_C56,    656
        .equ    SLOT_C16,    664
        .equ    SLOT_CBDEN,  672
        .equ    SLOT_P,      680
        .equ    SLOT_M,      704
        .equ    SLOT_D1,     728
        .equ    SLOT_D2,     736
        .equ    SLOT_D3,     744
        .equ    SLOT_CL,     752
        .equ    SLOT_CR,     760
        .equ    FRAMESZ,     768

/* --------------------------------------------------------------
 *  flattening factor ftilde_j ;  %rbp points at cell f,
 *  joff = 56*(j-f) relative to that cell
 * -------------------------------------------------------------- */
        .macro  FT_J joff, dest
        movsd   \joff+88(%rbp), %xmm0
        subsd   \joff-24(%rbp), %xmm0
        andpd   .LC_abs(%rip), %xmm0
        movsd   \joff+144(%rbp), %xmm1
        subsd   \joff-80(%rbp), %xmm1
        andpd   .LC_abs(%rip), %xmm1
        maxsd   .LC_eta(%rip), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   \joff+40(%rbp), %xmm3
        mulsd   \joff+32(%rbp), %xmm3
        divsd   %xmm3, %xmm0
        movsd   .LC_085(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   SLOT_CBDEN(%rsp), %xmm3
        minsd   .LC_one(%rip), %xmm3
        maxsd   .LC_zero(%rip), %xmm3
        movsd   \joff+64(%rbp), %xmm4
        movsd   \joff-48(%rbp), %xmm5
        ucomisd %xmm5, %xmm4
        jb      2f
        movsd   .LC_one(%rip), %xmm3
        jmp     3f
2:
        movsd   .LC_075(%rip), %xmm4
        subsd   %xmm0, %xmm4
        addsd   %xmm4, %xmm4
        minsd   .LC_one(%rip), %xmm4
        maxsd   %xmm4, %xmm3
3:
        movsd   %xmm3, \dest(%rsp)
        .endm

/* --------------------------------------------------------------
 *  WENO5 reconstruction of all 7 variables of one cell.
 *  breg  : pointer to the cell (first variable of that cell)
 *  qpreg : base of the q+ destination (7 doubles)
 *  qmreg : base of the q- destination (7 doubles)
 *  flslot: stack slot holding f_C
 * -------------------------------------------------------------- */
        .macro  RECON_CELL breg, qpreg, qmreg, flslot
        xorl    %r11d, %r11d
        movq    \breg, %rax
.Lrc\@:
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   0(%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4

        /* beta1 */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   SLOT_C1312(%rsp), %xmm6
        movsd   %xmm1, %xmm5
        mulsd   .LC_four(%rip), %xmm5
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm5
        mulsd   .LC_three(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quarter(%rip), %xmm7
        addsd   %xmm7, %xmm6

        /* beta2 */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm1, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   SLOT_C1312(%rsp), %xmm7
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quarter(%rip), %xmm5
        addsd   %xmm5, %xmm7

        /* beta3 */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   SLOT_C1312(%rsp), %xmm8
        movsd   %xmm2, %xmm5
        mulsd   .LC_three(%rip), %xmm5
        movsd   %xmm3, %xmm9
        mulsd   .LC_four(%rip), %xmm9
        subsd   %xmm9, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quarter(%rip), %xmm5
        addsd   %xmm5, %xmm8

        /* tau5 = |beta1 - beta3| */
        movsd   %xmm6, %xmm9
        subsd   %xmm8, %xmm9
        andpd   .LC_abs(%rip), %xmm9

        /* d1 = 1 + tau5/(beta1 + 1e-36) */
        movsd   %xmm6, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .LC_one(%rip), %xmm11
        movsd   %xmm11, SLOT_D1(%rsp)

        /* d2 */
        movsd   %xmm7, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .LC_one(%rip), %xmm11
        movsd   %xmm11, SLOT_D2(%rsp)

        /* d3 */
        movsd   %xmm8, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .LC_one(%rip), %xmm11
        movsd   %xmm11, SLOT_D3(%rsp)

        /* P1 */
        movsd   %xmm0, %xmm8
        mulsd   SLOT_C13(%rsp), %xmm8
        movsd   %xmm1, %xmm9
        mulsd   SLOT_C76(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   SLOT_C116(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, SLOT_P(%rsp)

        /* P2 */
        movsd   %xmm1, %xmm8
        mulsd   SLOT_C16(%rsp), %xmm8
        xorpd   %xmm9, %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm2, %xmm8
        mulsd   SLOT_C56(%rsp), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm3, %xmm8
        mulsd   SLOT_C13(%rsp), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, SLOT_P+8(%rsp)

        /* P3 */
        movsd   %xmm2, %xmm8
        mulsd   SLOT_C13(%rsp), %xmm8
        movsd   %xmm3, %xmm9
        mulsd   SLOT_C56(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm4, %xmm9
        mulsd   SLOT_C16(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, SLOT_P+16(%rsp)

        /* M1 */
        movsd   %xmm0, %xmm8
        mulsd   SLOT_C16(%rsp), %xmm8
        xorpd   %xmm9, %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm1, %xmm8
        mulsd   SLOT_C56(%rsp), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm2, %xmm8
        mulsd   SLOT_C13(%rsp), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, SLOT_M(%rsp)

        /* M2 */
        movsd   %xmm1, %xmm8
        mulsd   SLOT_C13(%rsp), %xmm8
        movsd   %xmm2, %xmm9
        mulsd   SLOT_C56(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm3, %xmm9
        mulsd   SLOT_C16(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, SLOT_M+8(%rsp)

        /* M3 */
        movsd   %xmm2, %xmm8
        mulsd   SLOT_C116(%rsp), %xmm8
        movsd   %xmm3, %xmm9
        mulsd   SLOT_C76(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm4, %xmm9
        mulsd   SLOT_C13(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, SLOT_M+16(%rsp)

        /* q+ */
        movsd   SLOT_D1(%rsp), %xmm10
        mulsd   .LC_g01(%rip), %xmm10
        movsd   SLOT_D2(%rsp), %xmm11
        mulsd   .LC_g06(%rip), %xmm11
        movsd   SLOT_D3(%rsp), %xmm12
        mulsd   .LC_g03(%rip), %xmm12
        movsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        divsd   %xmm13, %xmm10
        divsd   %xmm13, %xmm11
        divsd   %xmm13, %xmm12
        mulsd   SLOT_P(%rsp), %xmm10
        movsd   %xmm11, %xmm14
        mulsd   SLOT_P+8(%rsp), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   SLOT_P+16(%rsp), %xmm12
        addsd   %xmm12, %xmm10
        movsd   \flslot(%rsp), %xmm15
        mulsd   %xmm15, %xmm10
        movsd   .LC_one(%rip), %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movsd   %xmm10, %xmm9

        /* q- */
        movsd   SLOT_D1(%rsp), %xmm10
        mulsd   .LC_g03(%rip), %xmm10
        movsd   SLOT_D2(%rsp), %xmm11
        mulsd   .LC_g06(%rip), %xmm11
        movsd   SLOT_D3(%rsp), %xmm12
        mulsd   .LC_g01(%rip), %xmm12
        movsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        divsd   %xmm13, %xmm10
        divsd   %xmm13, %xmm11
        divsd   %xmm13, %xmm12
        mulsd   SLOT_M(%rsp), %xmm10
        movsd   %xmm11, %xmm14
        mulsd   SLOT_M+8(%rsp), %xmm14
        addsd   %xmm14, %xmm10
        mulsd   SLOT_M+16(%rsp), %xmm12
        addsd   %xmm12, %xmm10
        movsd   \flslot(%rsp), %xmm15
        mulsd   %xmm15, %xmm10
        movsd   .LC_one(%rip), %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movsd   %xmm10, %xmm13

        /* limiter */
        movsd   %xmm9, %xmm14
        subsd   %xmm2, %xmm14
        movsd   %xmm2, %xmm15
        subsd   %xmm13, %xmm15
        mulsd   %xmm15, %xmm14
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm14
        ja      .Lrcok\@
        jp      .Lrcok\@
        movsd   %xmm2, %xmm9
        movsd   %xmm2, %xmm13
.Lrcok\@:
        movsd   %xmm9, (\qpreg, %r11, 8)
        movsd   %xmm13, (\qmreg, %r11, 8)
        addq    $8, %rax
        incl    %r11d
        cmpl    $7, %r11d
        jl      .Lrc\@
        .endm

/* --------------------------------------------------------------
 *  U, F and sound speed of one (floored) state
 * -------------------------------------------------------------- */
        .macro  PHYS_STATE sbase, ubase, fbase, cslot
        movsd   \sbase+0(%rsp), %xmm0
        movsd   \sbase+8(%rsp), %xmm1
        movsd   \sbase+16(%rsp), %xmm2
        movsd   \sbase+24(%rsp), %xmm3
        movsd   \sbase+32(%rsp), %xmm4
        movsd   \sbase+40(%rsp), %xmm5
        movsd   \sbase+48(%rsp), %xmm6
        movsd   %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, \cslot(%rsp)
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .LC_half(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm6, %xmm8
        movsd   %xmm0, \ubase+0(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \ubase+8(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \ubase+16(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \ubase+24(%rsp)
        movsd   %xmm8, \ubase+32(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \fbase+0(%rsp)
        movsd   %xmm9, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, \fbase+8(%rsp)
        movsd   %xmm9, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, \fbase+16(%rsp)
        movsd   %xmm9, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, \fbase+24(%rsp)
        movsd   %xmm8, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \fbase+32(%rsp)
        .endm

/* =========================================================== */
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAMESZ, %rsp

        movq    %rdi, SLOT_N(%rsp)
        movq    %rsi, SLOT_Q(%rsp)
        movq    %rdx, SLOT_SH(%rsp)
        movq    %rcx, SLOT_HY(%rsp)
        movsd   %xmm0, SLOT_TINY(%rsp)
        movsd   %xmm1, SLOT_SD(%rsp)
        movsd   %xmm2, SLOT_SP(%rsp)
        movsd   %xmm3, SLOT_CV(%rsp)

        /* style constants */
        movsd   .LC_thirteen(%rip), %xmm0
        divsd   .LC_twelve(%rip), %xmm0
        movsd   %xmm0, SLOT_C1312(%rsp)
        movsd   .LC_one(%rip), %xmm0
        divsd   .LC_three(%rip), %xmm0
        movsd   %xmm0, SLOT_C13(%rsp)
        movsd   .LC_seven(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C76(%rsp)
        movsd   .LC_eleven(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C116(%rsp)
        movsd   .LC_five(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C56(%rsp)
        movsd   .LC_one(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C16(%rsp)
        movsd   .LC_085(%rip), %xmm0
        subsd   .LC_075(%rip), %xmm0
        movsd   %xmm0, SLOT_CBDEN(%rsp)

        movq    SLOT_Q(%rsp), %r12
        movq    SLOT_SH(%rsp), %r13
        movq    %r8, %r14
        movq    SLOT_N(%rsp), %rbx
        xorq    %r15, %r15

/* ------------------------- face loop ------------------------- */
.Lface:
        cmpq    %rbx, %r15
        jg      .Ldone

        /* %rbp = address of cell f */
        leaq    4(%r15), %rax
        imulq   $56, %rax
        addq    %r12, %rax
        movq    %rax, %rbp

        /* flattening */
        FT_J    -112, SLOT_FT0
        FT_J    -56,  SLOT_FT1
        FT_J    0,    SLOT_FT2
        FT_J    56,   SLOT_FT3
        movsd   SLOT_FT0(%rsp), %xmm0
        minsd   SLOT_FT1(%rsp), %xmm0
        minsd   SLOT_FT2(%rsp), %xmm0
        movsd   %xmm0, SLOT_FA(%rsp)
        movsd   SLOT_FT1(%rsp), %xmm1
        minsd   SLOT_FT2(%rsp), %xmm1
        minsd   SLOT_FT3(%rsp), %xmm1
        movsd   %xmm1, SLOT_FB(%rsp)

        /* cell A = f-1 : use q+ */
        leaq    -56(%rbp), %rsi
        leaq    SLOT_L(%rsp), %rdx
        leaq    SLOT_S(%rsp), %rdi
        RECON_CELL %rsi, %rdx, %rdi, SLOT_FA

        /* cell B = f : use q- */
        leaq    0(%rbp), %rsi
        leaq    SLOT_S(%rsp), %rdx
        leaq    SLOT_R(%rsp), %rdi
        RECON_CELL %rsi, %rdx, %rdi, SLOT_FB

        /* floors */
        movsd   SLOT_L+0(%rsp), %xmm0
        maxsd   SLOT_SD(%rsp), %xmm0
        movsd   %xmm0, SLOT_L+0(%rsp)
        movsd   SLOT_L+32(%rsp), %xmm1
        maxsd   SLOT_SP(%rsp), %xmm1
        movsd   %xmm1, SLOT_L+32(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm2
        maxsd   SLOT_SD(%rsp), %xmm2
        movsd   %xmm2, SLOT_R+0(%rsp)
        movsd   SLOT_R+32(%rsp), %xmm3
        maxsd   SLOT_SP(%rsp), %xmm3
        movsd   %xmm3, SLOT_R+32(%rsp)

        /* degenerate state test */
        movsd   SLOT_TINY(%rsp), %xmm4
        ucomisd %xmm4, %xmm0
        jb      .Lzero
        ucomisd %xmm4, %xmm1
        jb      .Lzero
        ucomisd %xmm4, %xmm2
        jb      .Lzero
        ucomisd %xmm4, %xmm3
        jb      .Lzero

        /* conserved states and fluxes */
        PHYS_STATE SLOT_L, SLOT_ULL, SLOT_UFL, SLOT_CL
        PHYS_STATE SLOT_R, SLOT_URR, SLOT_UFR, SLOT_CR

        /* S_L = min(u_L-c_L, u_R-c_R) */
        movsd   SLOT_L+8(%rsp), %xmm0
        subsd   SLOT_CL(%rsp), %xmm0
        movsd   SLOT_R+8(%rsp), %xmm1
        subsd   SLOT_CR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SLOT_SL(%rsp)
        /* S_R = max(u_L+c_L, u_R+c_R) */
        movsd   SLOT_L+8(%rsp), %xmm0
        addsd   SLOT_CL(%rsp), %xmm0
        movsd   SLOT_R+8(%rsp), %xmm1
        addsd   SLOT_CR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SLOT_SR(%rsp)

        /* N_L, N_R */
        movsd   SLOT_SL(%rsp), %xmm0
        subsd   SLOT_L+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_NL(%rsp)
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_R+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_NR(%rsp)

        /* q* */
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+8(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        movsd   SLOT_L+0(%rsp), %xmm2
        mulsd   SLOT_L+8(%rsp), %xmm2
        mulsd   SLOT_NL(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        addsd   SLOT_L+32(%rsp), %xmm1
        subsd   SLOT_R+32(%rsp), %xmm1
        movsd   SLOT_R+0(%rsp), %xmm3
        mulsd   SLOT_NR(%rsp), %xmm3
        movsd   SLOT_L+0(%rsp), %xmm4
        mulsd   SLOT_NL(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm3, %xmm1
        movsd   %xmm1, SLOT_QS(%rsp)

        /* p* */
        movsd   SLOT_L+0(%rsp), %xmm0
        mulsd   SLOT_NL(%rsp), %xmm0
        movsd   SLOT_QS(%rsp), %xmm1
        subsd   SLOT_L+8(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   SLOT_L+32(%rsp), %xmm0
        movsd   %xmm0, SLOT_PS(%rsp)

        /* D_L, D_R */
        movsd   SLOT_SL(%rsp), %xmm0
        subsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_DL(%rsp)
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_DR(%rsp)

        /* U*_L */
        movsd   SLOT_L+0(%rsp), %xmm0
        mulsd   SLOT_NL(%rsp), %xmm0
        divsd   SLOT_DL(%rsp), %xmm0
        movsd   %xmm0, SLOT_USL+0(%rsp)
        mulsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_USL+8(%rsp)
        movsd   SLOT_L+0(%rsp), %xmm1
        mulsd   SLOT_L+16(%rsp), %xmm1
        mulsd   SLOT_NL(%rsp), %xmm1
        divsd   SLOT_DL(%rsp), %xmm1
        movsd   %xmm1, SLOT_USL+16(%rsp)
        movsd   SLOT_L+0(%rsp), %xmm1
        mulsd   SLOT_L+24(%rsp), %xmm1
        mulsd   SLOT_NL(%rsp), %xmm1
        divsd   SLOT_DL(%rsp), %xmm1
        movsd   %xmm1, SLOT_USL+24(%rsp)
        movsd   SLOT_ULL+32(%rsp), %xmm2
        mulsd   SLOT_NL(%rsp), %xmm2
        movsd   SLOT_PS(%rsp), %xmm3
        mulsd   SLOT_QS(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   SLOT_L+32(%rsp), %xmm3
        mulsd   SLOT_L+8(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   SLOT_DL(%rsp), %xmm2
        movsd   %xmm2, SLOT_USL+32(%rsp)

        /* U*_R */
        movsd   SLOT_R+0(%rsp), %xmm0
        mulsd   SLOT_NR(%rsp), %xmm0
        divsd   SLOT_DR(%rsp), %xmm0
        movsd   %xmm0, SLOT_USR+0(%rsp)
        mulsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_USR+8(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+16(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        divsd   SLOT_DR(%rsp), %xmm1
        movsd   %xmm1, SLOT_USR+16(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+24(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        divsd   SLOT_DR(%rsp), %xmm1
        movsd   %xmm1, SLOT_USR+24(%rsp)
        movsd   SLOT_URR+32(%rsp), %xmm2
        mulsd   SLOT_NR(%rsp), %xmm2
        movsd   SLOT_PS(%rsp), %xmm3
        mulsd   SLOT_QS(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   SLOT_R+32(%rsp), %xmm3
        mulsd   SLOT_R+8(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   SLOT_DR(%rsp), %xmm2
        movsd   %xmm2, SLOT_USR+32(%rsp)

        /* ---------------- flux selection ---------------- */
        cmpq    $0, SLOT_HY(%rsp)
        je      .Lstd
        movq    (%r13,%r15,8), %rax
        orq     8(%r13,%r15,8), %rax
        je      .Lstd

        /* hybrid with shock */
        movsd   SLOT_SL(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        ja      .LresFL
        jp      .LresHLL
        movsd   SLOT_SR(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jp      .LresHLL
        jb      .LresFR
        jmp     .LresHLL

.Lstd:
        movsd   SLOT_SL(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .LresFL
        jp      .LresFR
        movsd   SLOT_QS(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .LresUSL
        jp      .LresFR
        movsd   SLOT_SR(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .LresUSR
        jmp     .LresFR

        /* F_L */
.LresFL:
        movsd   SLOT_UFL+0(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+0(%rsp)
        movsd   SLOT_UFL+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+8(%rsp)
        movsd   SLOT_UFL+16(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+16(%rsp)
        movsd   SLOT_UFL+24(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+24(%rsp)
        movsd   SLOT_UFL+32(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+32(%rsp)
        jmp     .Lvisc

        /* F_R */
.LresFR:
        movsd   SLOT_UFR+0(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+0(%rsp)
        movsd   SLOT_UFR+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+8(%rsp)
        movsd   SLOT_UFR+16(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+16(%rsp)
        movsd   SLOT_UFR+24(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+24(%rsp)
        movsd   SLOT_UFR+32(%rsp), %xmm0
        movsd   %xmm0, SLOT_RES+32(%rsp)
        jmp     .Lvisc

        /* F_L + S_L (U*_L - U_L) */
.LresUSL:
        xorl    %r10d, %r10d
.Lusl:
        movsd   SLOT_USL(%rsp,%r10,8), %xmm0
        subsd   SLOT_ULL(%rsp,%r10,8), %xmm0
        mulsd   SLOT_SL(%rsp), %xmm0
        addsd   SLOT_UFL(%rsp,%r10,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%r10,8)
        incl    %r10d
        cmpl    $5, %r10d
        jl      .Lusl
        jmp     .Lvisc

        /* F_R + S_R (U*_R - U_R) */
.LresUSR:
        xorl    %r10d, %r10d
.Lusr:
        movsd   SLOT_USR(%rsp,%r10,8), %xmm0
        subsd   SLOT_URR(%rsp,%r10,8), %xmm0
        mulsd   SLOT_SR(%rsp), %xmm0
        addsd   SLOT_UFR(%rsp,%r10,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%r10,8)
        incl    %r10d
        cmpl    $5, %r10d
        jl      .Lusr
        jmp     .Lvisc

        /* HLL: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
.LresHLL:
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_SL(%rsp), %xmm0
        movsd   %xmm0, %xmm6
        movsd   SLOT_SR(%rsp), %xmm0
        mulsd   SLOT_SL(%rsp), %xmm0
        movsd   %xmm0, %xmm7
        xorl    %r10d, %r10d
.Lhll:
        movsd   SLOT_UFL(%rsp,%r10,8), %xmm0
        mulsd   SLOT_SR(%rsp), %xmm0
        movsd   SLOT_UFR(%rsp,%r10,8), %xmm1
        mulsd   SLOT_SL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   SLOT_URR(%rsp,%r10,8), %xmm1
        subsd   SLOT_ULL(%rsp,%r10,8), %xmm1
        mulsd   %xmm7, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%r10,8)
        incl    %r10d
        cmpl    $5, %r10d
        jl      .Lhll
        jmp     .Lvisc

        /* zero Riemann flux */
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, SLOT_RES+0(%rsp)
        movsd   %xmm0, SLOT_RES+8(%rsp)
        movsd   %xmm0, SLOT_RES+16(%rsp)
        movsd   %xmm0, SLOT_RES+24(%rsp)
        movsd   %xmm0, SLOT_RES+32(%rsp)

        /* artificial viscosity from the raw cells */
.Lvisc:
        movsd   -48(%rbp), %xmm0
        subsd   8(%rbp), %xmm0
        maxsd   .LC_zero(%rip), %xmm0
        mulsd   SLOT_CV(%rsp), %xmm0            /* nu */

        /* mass  */
        movsd   -56(%rbp), %xmm1
        subsd   0(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   SLOT_RES+0(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, SLOT_RES+0(%rsp)

        /* x-momentum */
        movsd   -56(%rbp), %xmm1
        mulsd   -48(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   8(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   SLOT_RES+8(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, SLOT_RES+8(%rsp)

        /* y-momentum */
        movsd   -56(%rbp), %xmm1
        mulsd   -40(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   16(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   SLOT_RES+16(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, SLOT_RES+16(%rsp)

        /* z-momentum */
        movsd   -56(%rbp), %xmm1
        mulsd   -32(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   24(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   SLOT_RES+24(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, SLOT_RES+24(%rsp)

        /* E^v_A */
        movsd   -48(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -56(%rbp), %xmm2
        mulsd   .LC_half(%rip), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   -8(%rbp), %xmm2
        /* E^v_B */
        movsd   8(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rbp), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rbp), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   0(%rbp), %xmm4
        mulsd   .LC_half(%rip), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   48(%rbp), %xmm4
        subsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2
        movsd   SLOT_RES+32(%rsp), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, SLOT_RES+32(%rsp)

        /* store the face flux */
        imulq   $40, %r15, %rax
        addq    %r14, %rax
        movsd   SLOT_RES+0(%rsp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   SLOT_RES+8(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   SLOT_RES+16(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   SLOT_RES+24(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   SLOT_RES+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)

        incq    %r15
        jmp     .Lface

.Ldone:
        addq    $FRAMESZ, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

/* ------------------------- constants ------------------------- */
        .section .rodata
        .balign 16
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_six:        .double 6.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_twelve:     .double 12.0
.LC_thirteen:   .double 13.0
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_eta:        .double 1e-99
.LC_eps36:      .double 1e-36
.LC_g01:        .double 0.1
.LC_g03:        .double 0.3
.LC_g06:        .double 0.6

        .section .note.GNU-stack,"",@progbits
