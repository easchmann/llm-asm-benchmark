/* ni_faceflux: face fluxes of a compressible-flow solver (WENO + HLLC/HLL) */
/* call-id: 297459 */

        .text

/* ---------------- constants ---------------- */
        .section .rodata
        .align 8
c_zero:     .double 0.0
c_one:      .double 1.0
c_half:     .double 0.5
c_eta:      .double 1e-99
c_eps36:    .double 1e-36
c_085:      .double 0.85
c_075:      .double 0.75
c_010:      .double 0.10
c_inv_010:  .double 10.0            /* 1/(0.85-0.75) */
c_inv_050:  .double 2.0             /* 1/(0.75-0.25) */
c_1_3:      .double 0.3333333333333333333333333333
c_7_6:      .double 1.1666666666666666666666666667
c_11_6:     .double 1.8333333333333333333333333333
c_1_6:      .double 0.1666666666666666666666666667
c_5_6:      .double 0.8333333333333333333333333333
c_13_12:    .double 1.0833333333333333333333333333
c_1_4:      .double 0.25
c_two:      .double 2.0
c_three:    .double 3.0
c_four:     .double 4.0
c_g1p:      .double 0.1
c_g2p:      .double 0.6
c_g3p:      .double 0.3
c_absmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff

/*
 * Stack frame layout (rbp-relative), all 8-byte slots.
 *
 *  -8   : n
 * -16   : q
 * -24   : shock
 * -32   : hybrid
 * -40   : tiny
 * -48   : smalldens
 * -56   : smallpres
 * -64   : cvisc
 * -72   : flux
 * -80   : loop counter / current face f
 * -88   : scratch
 *
 * VL (Q+ of cell A) : 7 doubles at -160 .. -104
 * VR (Q- of cell B) : 7 doubles at -224 .. -168
 * state buffers for the "previous cell" plus-side reconstruction:
 *   PREVP: 7 doubles at -288 .. -232   (Q+ of cell f-1, carried)
 *
 * work area for reconstruction of one cell (both + and -):
 *   RP : 7 doubles at -352 .. -296
 *   RM : 7 doubles at -416 .. -360
 *
 * FL : 5 doubles  -456 .. -424
 * FR : 5 doubles  -496 .. -464
 * UL : 5 doubles  -536 .. -504
 * UR : 5 doubles  -576 .. -544
 * USL: 5 doubles  -616 .. -584
 * USR: 5 doubles  -656 .. -624
 * OUT: 5 doubles  -696 .. -664
 *
 * misc scalars:
 * -704 : SL
 * -712 : SR
 * -720 : qstar
 * -728 : pstar
 * -736 : cL
 * -744 : cR
 * -752 : nu
 * -760 : H flag
 * -768 : zeroflag
 * -776 : f_C (flattening)
 * -784 : saved q pointer for current cell
 * -792 : scratch2
 * -800 : scratch3
 */

#define S_N        -8
#define S_Q       -16
#define S_SHOCK   -24
#define S_HYBRID  -32
#define S_TINY    -40
#define S_SDENS   -48
#define S_SPRES   -56
#define S_CVISC   -64
#define S_FLUX    -72
#define S_F       -80
#define S_SCR     -88

#define S_VL     -160
#define S_VR     -224
#define S_PREVP  -288
#define S_RP     -352
#define S_RM     -416
#define S_FLX    -456
#define S_FRX    -496
#define S_UL     -536
#define S_UR     -576
#define S_USL    -616
#define S_USR    -656
#define S_OUT    -696
#define S_SL     -704
#define S_SR     -712
#define S_QSTAR  -720
#define S_PSTAR  -728
#define S_CL     -736
#define S_CR     -744
#define S_NU     -752
#define S_HFLAG  -760
#define S_ZFLAG  -768
#define S_FC     -776
#define S_CELLQ  -784

        .globl ni_faceflux
        .type  ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1024, %rsp

        /* arguments:
           rdi = n, rsi = q, rdx = shock, rcx = hybrid,
           xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc,
           r8 = flux  */
        movq    %rdi, S_N(%rbp)
        movq    %rsi, S_Q(%rbp)
        movq    %rdx, S_SHOCK(%rbp)
        movq    %rcx, S_HYBRID(%rbp)
        movsd   %xmm0, S_TINY(%rbp)
        movsd   %xmm1, S_SDENS(%rbp)
        movsd   %xmm2, S_SPRES(%rbp)
        movsd   %xmm3, S_CVISC(%rbp)
        movq    %r8,  S_FLUX(%rbp)

        /* ---- Precompute Q+ of cell -1 into PREVP ---- */
        movq    $-1, %r12               /* cell index C = -1 */
        call    .Lrecon_cell            /* fills RP (plus) and RM (minus) for cell r12 */
        leaq    S_RP(%rbp), %rsi
        leaq    S_PREVP(%rbp), %rdi
        movl    $7, %ecx
.Lcp0:  movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcp0

        /* ---- main loop over faces f = 0 .. n ---- */
        movq    $0, S_F(%rbp)

.Lface_loop:
        movq    S_F(%rbp), %rax
        cmpq    S_N(%rbp), %rax
        jg      .Ldone

        /* VL = PREVP  (Q+ of cell f-1) */
        leaq    S_PREVP(%rbp), %rsi
        leaq    S_VL(%rbp), %rdi
        movl    $7, %ecx
.Lcp1:  movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcp1

        /* reconstruct cell B = f : gives RM (minus side) and RP (plus, carried) */
        movq    S_F(%rbp), %r12
        call    .Lrecon_cell

        /* VR = RM */
        leaq    S_RM(%rbp), %rsi
        leaq    S_VR(%rbp), %rdi
        movl    $7, %ecx
.Lcp2:  movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcp2

        /* save RP into PREVP for the next face */
        leaq    S_RP(%rbp), %rsi
        leaq    S_PREVP(%rbp), %rdi
        movl    $7, %ecx
.Lcp3:  movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcp3

        /* ---- floors on density and pressure ---- */
        movsd   S_SDENS(%rbp), %xmm0
        movsd   S_VL+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+0(%rbp)
        movsd   S_SDENS(%rbp), %xmm0
        movsd   S_VR+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+0(%rbp)
        movsd   S_SPRES(%rbp), %xmm0
        movsd   S_VL+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+32(%rbp)
        movsd   S_SPRES(%rbp), %xmm0
        movsd   S_VR+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+32(%rbp)

        /* ---- shock flag H ---- */
        movq    S_SHOCK(%rbp), %rax
        movq    S_F(%rbp), %rcx         /* face f: cells f-1 and f -> shock[f] and shock[f+1] */
        movq    (%rax,%rcx,8), %r9      /* shock[(f-1)+1] */
        movq    8(%rax,%rcx,8), %r10    /* shock[f+1] */
        xorl    %r11d, %r11d
        testq   %r9, %r9
        jnz     .Lhset
        testq   %r10, %r10
        jz      .Lhdone
.Lhset: movl    $1, %r11d
.Lhdone:
        movq    %r11, S_HFLAG(%rbp)

        /* ---- zero-flux test ----
           if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> zero */
        movq    $0, S_ZFLAG(%rbp)
        movsd   S_TINY(%rbp), %xmm7
        pxor    %xmm6, %xmm6

        movsd   S_VL+0(%rbp), %xmm0
        call    .Lzchk
        movsd   S_VL+32(%rbp), %xmm0
        call    .Lzchk
        movsd   S_VR+0(%rbp), %xmm0
        call    .Lzchk
        movsd   S_VR+32(%rbp), %xmm0
        call    .Lzchk

        /* zero OUT initially */
        pxor    %xmm0, %xmm0
        movsd   %xmm0, S_OUT+0(%rbp)
        movsd   %xmm0, S_OUT+8(%rbp)
        movsd   %xmm0, S_OUT+16(%rbp)
        movsd   %xmm0, S_OUT+24(%rbp)
        movsd   %xmm0, S_OUT+32(%rbp)

        cmpq    $0, S_ZFLAG(%rbp)
        jne     .Lvisc

        /* ---------- Riemann solve ---------- */
        /* cL = sqrt(gamma_L p_L / rho_L) */
        movsd   S_VL+40(%rbp), %xmm0    /* gamma */
        mulsd   S_VL+32(%rbp), %xmm0    /* * p */
        divsd   S_VL+0(%rbp), %xmm0     /* / rho */
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, S_CL(%rbp)
        movsd   S_VR+40(%rbp), %xmm0
        mulsd   S_VR+32(%rbp), %xmm0
        divsd   S_VR+0(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, S_CR(%rbp)

        /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
        movsd   S_VL+8(%rbp), %xmm0
        subsd   S_CL(%rbp), %xmm0
        movsd   S_VR+8(%rbp), %xmm1
        subsd   S_CR(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, S_SL(%rbp)
        movsd   S_VL+8(%rbp), %xmm0
        addsd   S_CL(%rbp), %xmm0
        movsd   S_VR+8(%rbp), %xmm1
        addsd   S_CR(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, S_SR(%rbp)

        /* UL, FL from VL */
        leaq    S_VL(%rbp), %rsi
        leaq    S_UL(%rbp), %rdi
        leaq    S_FLX(%rbp), %rdx
        call    .Lmake_UF
        /* UR, FR from VR */
        leaq    S_VR(%rbp), %rsi
        leaq    S_UR(%rbp), %rdi
        leaq    S_FRX(%rbp), %rdx
        call    .Lmake_UF

        /* ---- hybrid HLL branch ---- */
        cmpq    $0, S_HYBRID(%rbp)
        je      .Lhllc
        cmpq    $0, S_HFLAG(%rbp)
        je      .Lhllc

        /* HLL */
        pxor    %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        ja      .Lhll_left              /* SL > 0 */
        /* SL <= 0 */
        movsd   S_SR(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jb      .Lhll_right             /* SR < 0 */
        /* middle */
        movsd   S_SR(%rbp), %xmm3       /* SR */
        movsd   S_SL(%rbp), %xmm4       /* SL */
        movsd   %xmm3, %xmm5
        subsd   %xmm4, %xmm5            /* SR - SL */
        xorl    %ecx, %ecx
.Lhll_mid_loop:
        movsd   S_FLX(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0            /* SR*FL */
        movsd   S_FRX(%rbp,%rcx,8), %xmm1
        mulsd   %xmm4, %xmm1            /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   S_UR(%rbp,%rcx,8), %xmm2
        subsd   S_UL(%rbp,%rcx,8), %xmm2
        mulsd   %xmm3, %xmm2
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhll_mid_loop
        jmp     .Lvisc

.Lhll_left:
        xorl    %ecx, %ecx
.Lhll_l_loop:
        movsd   S_FLX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhll_l_loop
        jmp     .Lvisc

.Lhll_right:
        xorl    %ecx, %ecx
.Lhll_r_loop:
        movsd   S_FRX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhll_r_loop
        jmp     .Lvisc

/* ---------- HLLC ---------- */
.Lhllc:
        /* NL = SL - uL ; NR = SR - uR */
        movsd   S_SL(%rbp), %xmm0
        subsd   S_VL+8(%rbp), %xmm0     /* NL */
        movsd   S_SR(%rbp), %xmm1
        subsd   S_VR+8(%rbp), %xmm1     /* NR */
        /* qstar numerator: rhoR*uR*NR - rhoL*uL*NL + pL - pR */
        movsd   S_VR+0(%rbp), %xmm2
        mulsd   S_VR+8(%rbp), %xmm2
        mulsd   %xmm1, %xmm2            /* rhoR uR NR */
        movsd   S_VL+0(%rbp), %xmm3
        mulsd   S_VL+8(%rbp), %xmm3
        mulsd   %xmm0, %xmm3            /* rhoL uL NL */
        subsd   %xmm3, %xmm2
        addsd   S_VL+32(%rbp), %xmm2
        subsd   S_VR+32(%rbp), %xmm2    /* numerator */
        /* denominator: rhoR*NR - rhoL*NL */
        movsd   S_VR+0(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   S_VL+0(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, S_QSTAR(%rbp)
        /* pstar = rhoL*NL*(qstar - uL) + pL */
        movsd   S_QSTAR(%rbp), %xmm5
        subsd   S_VL+8(%rbp), %xmm5
        movsd   S_VL+0(%rbp), %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   %xmm5, %xmm6
        addsd   S_VL+32(%rbp), %xmm6
        movsd   %xmm6, S_PSTAR(%rbp)

        /* U*_L */
        leaq    S_VL(%rbp), %rsi
        leaq    S_USL(%rbp), %rdi
        movsd   S_SL(%rbp), %xmm7
        leaq    S_UL(%rbp), %rdx
        call    .Lmake_Ustar
        /* U*_R */
        leaq    S_VR(%rbp), %rsi
        leaq    S_USR(%rbp), %rdi
        movsd   S_SR(%rbp), %xmm7
        leaq    S_UR(%rbp), %rdx
        call    .Lmake_Ustar

        pxor    %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jae     .Lhll_left              /* SL >= 0 -> FL */
        movsd   S_QSTAR(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jb      .Lhllc_qneg
        /* FL + SL*(U*L - UL) */
        movsd   S_SL(%rbp), %xmm3
        xorl    %ecx, %ecx
.Lhllc_l_loop:
        movsd   S_USL(%rbp,%rcx,8), %xmm0
        subsd   S_UL(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   S_FLX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhllc_l_loop
        jmp     .Lvisc

.Lhllc_qneg:
        movsd   S_SR(%rbp), %xmm0
        pxor    %xmm6, %xmm6
        ucomisd %xmm6, %xmm0
        jb      .Lhll_right             /* SR < 0 -> FR */
        /* FR + SR*(U*R - UR) */
        movsd   S_SR(%rbp), %xmm3
        xorl    %ecx, %ecx
.Lhllc_r_loop:
        movsd   S_USR(%rbp,%rcx,8), %xmm0
        subsd   S_UR(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   S_FRX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhllc_r_loop
        jmp     .Lvisc

/* ---------- artificial viscosity from unreconstructed cells ---------- */
.Lvisc:
        /* cell A = f-1 -> q + 7*(f-1+3) = q + 7*(f+2)
           cell B = f   -> q + 7*(f+3) */
        movq    S_Q(%rbp), %rax
        movq    S_F(%rbp), %rcx
        leaq    2(%rcx), %rdx
        imulq   $56, %rdx, %rdx
        leaq    (%rax,%rdx), %rsi       /* cell A */
        leaq    56(%rsi), %rdi          /* cell B */

        /* nu = cvisc * max(uA - uB, 0) */
        movsd   8(%rsi), %xmm0
        subsd   8(%rdi), %xmm0
        pxor    %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   S_CVISC(%rbp), %xmm0
        movsd   %xmm0, S_NU(%rbp)

        /* W_A - W_B, components 0,1,4 ; 2,3 are zero */
        /* mass: rhoA - rhoB */
        movsd   (%rsi), %xmm1
        subsd   (%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+0(%rbp), %xmm1
        movsd   %xmm1, S_OUT+0(%rbp)
        /* x-mom: rhoA uA - rhoB uB */
        movsd   (%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        movsd   (%rdi), %xmm2
        mulsd   8(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+8(%rbp), %xmm1
        movsd   %xmm1, S_OUT+8(%rbp)
        /* energy: EA - EB with E = 0.5 rho |u|^2 + eps */
        movsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%rsi), %xmm1
        mulsd   c_half(%rip), %xmm1
        addsd   48(%rsi), %xmm1         /* EA */
        movsd   8(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        movsd   24(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        mulsd   (%rdi), %xmm3
        mulsd   c_half(%rip), %xmm3
        addsd   48(%rdi), %xmm3         /* EB */
        subsd   %xmm3, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+32(%rbp), %xmm1
        movsd   %xmm1, S_OUT+32(%rbp)

        /* store */
        movq    S_FLUX(%rbp), %rax
        movq    S_F(%rbp), %rcx
        imulq   $40, %rcx, %rcx
        addq    %rcx, %rax
        movsd   S_OUT+0(%rbp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   S_OUT+8(%rbp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   S_OUT+16(%rbp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   S_OUT+24(%rbp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   S_OUT+32(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)

        incq    S_F(%rbp)
        jmp     .Lface_loop

.Ldone:
        addq    $1024, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ------------------------------------------------------------------
 * .Lzchk : if (0 < xmm0 < xmm7) set ZFLAG.  xmm6 = 0.
 * clobbers xmm1, flags
 * ------------------------------------------------------------------ */
.Lzchk:
        ucomisd %xmm6, %xmm0            /* xmm0 vs 0 */
        jbe     .Lzchk_out              /* not > 0 (or NaN) */
        ucomisd %xmm7, %xmm0            /* xmm0 vs tau */
        jae     .Lzchk_out
        movq    $1, S_ZFLAG(%rbp)
.Lzchk_out:
        ret

/* ------------------------------------------------------------------
 * .Lmake_UF : from state at rsi (7 doubles) build U at rdi (5) and F at rdx (5)
 * clobbers xmm0-xmm5, rax
 * ------------------------------------------------------------------ */
.Lmake_UF:
        /* E = 0.5*rho*(u^2+v^2+w^2) + eps */
        movsd   8(%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rsi), %xmm0
        mulsd   c_half(%rip), %xmm0
        addsd   48(%rsi), %xmm0         /* E in xmm0 */

        /* U = (rho, rho u, E) -> but 5 slots: spec says U_s = (rho, rho u, E).
           For the vector algebra with 5-component fluxes, the transverse
           momenta and the slot ordering follow (rho, rho u, rho v, rho w, E). */
        movsd   (%rsi), %xmm1           /* rho */
        movsd   %xmm1, 0(%rdi)
        movsd   %xmm1, %xmm2
        mulsd   8(%rsi), %xmm2          /* rho u */
        movsd   %xmm2, 8(%rdi)
        movsd   %xmm1, %xmm3
        mulsd   16(%rsi), %xmm3         /* rho v */
        movsd   %xmm3, 16(%rdi)
        movsd   %xmm1, %xmm4
        mulsd   24(%rsi), %xmm4         /* rho w */
        movsd   %xmm4, 24(%rdi)
        movsd   %xmm0, 32(%rdi)         /* E */

        /* F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u) */
        movsd   %xmm2, 0(%rdx)          /* rho u */
        movsd   %xmm2, %xmm5
        mulsd   8(%rsi), %xmm5
        addsd   32(%rsi), %xmm5
        movsd   %xmm5, 8(%rdx)
        movsd   %xmm2, %xmm5
        mulsd   16(%rsi), %xmm5
        movsd   %xmm5, 16(%rdx)
        movsd   %xmm2, %xmm5
        mulsd   24(%rsi), %xmm5
        movsd   %xmm5, 24(%rdx)
        movsd   %xmm0, %xmm5
        addsd   32(%rsi), %xmm5
        mulsd   8(%rsi), %xmm5
        movsd   %xmm5, 32(%rdx)
        ret

/* ------------------------------------------------------------------
 * .Lmake_Ustar : state at rsi, S_s in xmm7, U_s at rdx -> U* at rdi
 *   N = S - u ;  D = S - qstar
 *   U* = (rho N/D, (rho N/D) qstar, rho v N/D, rho w N/D,
 *         (E N + p* qstar - p u)/D)
 * clobbers xmm0-xmm5
 * ------------------------------------------------------------------ */
.Lmake_Ustar:
        movsd   %xmm7, %xmm0
        subsd   8(%rsi), %xmm0          /* N */
        movsd   %xmm7, %xmm1
        subsd   S_QSTAR(%rbp), %xmm1    /* D */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* N/D */
        movsd   (%rsi), %xmm3
        mulsd   %xmm2, %xmm3            /* rho N/D */
        movsd   %xmm3, 0(%rdi)
        movsd   %xmm3, %xmm4
        mulsd   S_QSTAR(%rbp), %xmm4
        movsd   %xmm4, 8(%rdi)
        movsd   %xmm3, %xmm4
        mulsd   16(%rsi), %xmm4
        movsd   %xmm4, 16(%rdi)
        movsd   %xmm3, %xmm4
        mulsd   24(%rsi), %xmm4
        movsd   %xmm4, 24(%rdi)
        /* energy */
        movsd   32(%rdx), %xmm4         /* E (from U_s) */
        mulsd   %xmm0, %xmm4            /* E N */
        movsd   S_PSTAR(%rbp), %xmm5
        mulsd   S_QSTAR(%rbp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   32(%rsi), %xmm5
        mulsd   8(%rsi), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, 32(%rdi)
        ret

/* ==================================================================
 * .Lrecon_cell : reconstruct cell C = %r12.
 *   Output: RP[0..6] = Q+ , RM[0..6] = Q-
 *   Uses flattening factor f_C.
 *   clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,rbx,r13,r14,xmm*
 * ================================================================== */
.Lrecon_cell:
        push    %r12
        push    %r13
        push    %r14
        push    %rbx

        /* base pointer to cell C: q + 7*(C+3) doubles = q + 56*(C+3) bytes */
        movq    S_Q(%rbp), %rax
        leaq    3(%r12), %rcx
        imulq   $56, %rcx, %rcx
        addq    %rcx, %rax
        movq    %rax, %rbx              /* rbx = &q[cell C][0] */
        movq    %rax, S_CELLQ(%rbp)

        /* ---------------- flattening ---------------- */
        /* Delta p = |p_{C+1} - p_{C-1}| */
        movsd   56+32(%rbx), %xmm0      /* p_{C+1} */
        subsd   -56+32(%rbx), %xmm0     /* - p_{C-1} */
        andpd   c_absmask(%rip), %xmm0  /* dp */
        movsd   %xmm0, %xmm6            /* keep dp */
        /* denom = max(eta, |p_{C+2} - p_{C-2}|) */
        movsd   112+32(%rbx), %xmm1
        subsd   -112+32(%rbx), %xmm1
        andpd   c_absmask(%rip), %xmm1
        movsd   c_eta(%rip), %xmm2
        maxsd   %xmm2, %xmm1
        movsd   %xmm6, %xmm3
        divsd   %xmm1, %xmm3            /* b */
        /* Z = dp / (gamma_C p_C) */
        movsd   40(%rbx), %xmm4
        mulsd   32(%rbx), %xmm4
        movsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5            /* Z */
        /* a = max(0, min(1, (0.85 - b)*10)) */
        movsd   c_085(%rip), %xmm0
        subsd   %xmm3, %xmm0
        mulsd   c_inv_010(%rip), %xmm0
        movsd   c_one(%rip), %xmm1
        minsd   %xmm1, %xmm0
        pxor    %xmm2, %xmm2
        maxsd   %xmm2, %xmm0            /* a */
        /* if u_{C+1} < u_C : f = max(a, min(1, (0.75 - Z)*2)) else f = 1 */
        movsd   56+8(%rbx), %xmm1       /* u_{C+1} */
        movsd   8(%rbx), %xmm2          /* u_C */
        ucomisd %xmm2, %xmm1
        jae     .Lflat_one
        movsd   c_075(%rip), %xmm3
        subsd   %xmm5, %xmm3
        mulsd   c_inv_050(%rip), %xmm3
        movsd   c_one(%rip), %xmm4
        minsd   %xmm4, %xmm3
        maxsd   %xmm0, %xmm3
        movsd   %xmm3, S_FC(%rbp)
        jmp     .Lflat_done
.Lflat_one:
        movsd   c_one(%rip), %xmm3
        movsd   %xmm3, S_FC(%rbp)
.Lflat_done:

        /* ---------------- per-variable WENO ---------------- */
        xorl    %r13d, %r13d            /* variable index v = 0..6 */
.Lvar_loop:
        /* load q_{-2..2} for variable v into xmm8..xmm12 */
        movq    %rbx, %rax
        leaq    (%rax,%r13,8), %rsi     /* &q[C][v] */
        movsd   -112(%rsi), %xmm8       /* q_{-2} */
        movsd   -56(%rsi), %xmm9        /* q_{-1} */
        movsd   0(%rsi), %xmm10         /* q_0  */
        movsd   56(%rsi), %xmm11        /* q_{+1} */
        movsd   112(%rsi), %xmm12       /* q_{+2} */

        /* ---- betas ---- */
        /* d1 = q_{-2} - 2 q_{-1} + q_0 */
        movsd   %xmm8, %xmm0
        movsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm10, %xmm0           /* d1 */
        movsd   %xmm0, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   c_13_12(%rip), %xmm1
        /* e1 = q_{-2} - 4 q_{-1} + 3 q_0 */
        movsd   %xmm8, %xmm2
        movsd   %xmm9, %xmm3
        mulsd   c_four(%rip), %xmm3
        subsd   %xmm3, %xmm2
        movsd   %xmm10, %xmm3
        mulsd   c_three(%rip), %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   c_1_4(%rip), %xmm2
        addsd   %xmm2, %xmm1            /* beta1 */
        movsd   %xmm1, %xmm13

        /* beta2 */
        movsd   %xmm9, %xmm0
        movsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm11, %xmm0
        movsd   %xmm0, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   c_13_12(%rip), %xmm1
        movsd   %xmm9, %xmm2
        subsd   %xmm11, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   c_1_4(%rip), %xmm2
        addsd   %xmm2, %xmm1            /* beta2 */
        movsd   %xmm1, %xmm14

        /* beta3 */
        movsd   %xmm10, %xmm0
        movsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm12, %xmm0
        movsd   %xmm0, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   c_13_12(%rip), %xmm1
        movsd   %xmm10, %xmm2
        mulsd   c_three(%rip), %xmm2
        movsd   %xmm11, %xmm3
        mulsd   c_four(%rip), %xmm3
        subsd   %xmm3, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   c_1_4(%rip), %xmm2
        addsd   %xmm2, %xmm1            /* beta3 */
        movsd   %xmm1, %xmm15

        /* tau5 = |beta1 - beta3| */
        movsd   %xmm13, %xmm0
        subsd   %xmm15, %xmm0
        andpd   c_absmask(%rip), %xmm0
        movsd   %xmm0, S_SCR(%rbp)      /* tau5 */

        /* r_k = 1 + tau5/(beta_k + 1e-36)  stored in xmm1,xmm2,xmm3 */
        movsd   c_eps36(%rip), %xmm4
        movsd   S_SCR(%rbp), %xmm5

        movsd   %xmm13, %xmm0
        addsd   %xmm4, %xmm0
        movsd   %xmm5, %xmm1
        divsd   %xmm0, %xmm1
        addsd   c_one(%rip), %xmm1      /* r1 */

        movsd   %xmm14, %xmm0
        addsd   %xmm4, %xmm0
        movsd   %xmm5, %xmm2
        divsd   %xmm0, %xmm2
        addsd   c_one(%rip), %xmm2      /* r2 */

        movsd   %xmm15, %xmm0
        addsd   %xmm4, %xmm0
        movsd   %xmm5, %xmm3
        divsd   %xmm0, %xmm3
        addsd   c_one(%rip), %xmm3      /* r3 */

        /* ---- plus side ---- */
        /* alpha+ = (0.1 r1, 0.6 r2, 0.3 r3) */
        movsd   %xmm1, %xmm4
        mulsd   c_g1p(%rip), %xmm4
        movsd   %xmm2, %xmm5
        mulsd   c_g2p(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_g3p(%rip), %xmm6
        movsd   %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7            /* sum */
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6            /* omega+ 1,2,3 */

        /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
        movsd   %xmm8, %xmm0
        mulsd   c_1_3(%rip), %xmm0
        movsd   %xmm9, %xmm7
        mulsd   c_7_6(%rip), %xmm7
        subsd   %xmm7, %xmm0
        movsd   %xmm10, %xmm7
        mulsd   c_11_6(%rip), %xmm7
        addsd   %xmm7, %xmm0
        mulsd   %xmm4, %xmm0            /* omega1 * P1 */
        /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
        movsd   %xmm9, %xmm7
        mulsd   c_1_6(%rip), %xmm7
        xorpd   %xmm2, %xmm2
        subsd   %xmm7, %xmm2
        movsd   %xmm10, %xmm7
        mulsd   c_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm2
        movsd   %xmm11, %xmm7
        mulsd   c_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm2
        mulsd   %xmm5, %xmm2
        addsd   %xmm2, %xmm0
        /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
        movsd   %xmm10, %xmm2
        mulsd   c_1_3(%rip), %xmm2
        movsd   %xmm11, %xmm7
        mulsd   c_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm2
        movsd   %xmm12, %xmm7
        mulsd   c_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm2
        mulsd   %xmm6, %xmm2
        addsd   %xmm2, %xmm0            /* weighted plus value */

        /* apply flattening: f*val + (1-f)*q0 */
        movsd   S_FC(%rbp), %xmm7
        mulsd   %xmm7, %xmm0
        movsd   c_one(%rip), %xmm2
        subsd   %xmm7, %xmm2
        movsd   %xmm10, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm0
        leaq    S_RP(%rbp), %rax
        movsd   %xmm0, (%rax,%r13,8)

        /* ---- minus side ---- */
        /* alpha- = (0.3 r1, 0.6 r2, 0.1 r3) */
        movsd   %xmm1, %xmm4
        mulsd   c_g3p(%rip), %xmm4      /* 0.3 */
        movsd   %xmm2, %xmm0            /* (scratch free) */
        movsd   %xmm1, %xmm0            /* unused, keep regs tidy */
        movsd   %xmm14, %xmm0           /* placeholder */
        /* recompute r2, r3 scaled */
        movsd   %xmm2, %xmm5            /* careful: xmm2 was clobbered */
        /* -> recompute r2 and r3 from betas */
        movsd   c_eps36(%rip), %xmm7
        movsd   S_SCR(%rbp), %xmm0
        movsd   %xmm14, %xmm5
        addsd   %xmm7, %xmm5
        movsd   %xmm0, %xmm2
        divsd   %xmm5, %xmm2
        addsd   c_one(%rip), %xmm2      /* r2 */
        mulsd   c_g2p(%rip), %xmm2      /* 0.6 r2 */
        movsd   %xmm15, %xmm5
        addsd   %xmm7, %xmm5
        movsd   %xmm0, %xmm6
        divsd   %xmm5, %xmm6
        addsd   c_one(%rip), %xmm6      /* r3 */
        mulsd   c_g1p(%rip), %xmm6      /* 0.1 r3 */
        movsd   %xmm2, %xmm5            /* 0.6 r2 */
        movsd   %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7            /* sum */
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6            /* omega- 1,2,3 */

        /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
        xorpd   %xmm0, %xmm0
        movsd   %xmm8, %xmm7
        mulsd   c_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm0
        movsd   %xmm9, %xmm7
        mulsd   c_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm0
        movsd   %xmm10, %xmm7
        mulsd   c_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm0
        mulsd   %xmm4, %xmm0
        /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
        movsd   %xmm9, %xmm2
        mulsd   c_1_3(%rip), %xmm2
        movsd   %xmm10, %xmm7
        mulsd   c_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm2
        movsd   %xmm11, %xmm7
        mulsd   c_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm2
        mulsd   %xmm5, %xmm2
        addsd   %xmm2, %xmm0
        /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
        movsd   %xmm10, %xmm2
        mulsd   c_11_6(%rip), %xmm2
        movsd   %xmm11, %xmm7
        mulsd   c_7_6(%rip), %xmm7
        subsd   %xmm7, %xmm2
        movsd   %xmm12, %xmm7
        mulsd   c_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm2
        mulsd   %xmm6, %xmm2
        addsd   %xmm2, %xmm0            /* weighted minus value */

        /* flattening */
        movsd   S_FC(%rbp), %xmm7
        mulsd   %xmm7, %xmm0
        movsd   c_one(%rip), %xmm2
        subsd   %xmm7, %xmm2
        movsd   %xmm10, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm0
        leaq    S_RM(%rbp), %rax
        movsd   %xmm0, (%rax,%r13,8)

        /* monotonicity check:
           if (q+ - q0)*(q0 - q-) <= 0 -> both = q0 */
        leaq    S_RP(%rbp), %rax
        movsd   (%rax,%r13,8), %xmm1    /* q+ */
        leaq    S_RM(%rbp), %rcx
        movsd   (%rcx,%r13,8), %xmm2    /* q- */
        subsd   %xmm10, %xmm1           /* q+ - q0 */
        movsd   %xmm10, %xmm3
        subsd   %xmm2, %xmm3            /* q0 - q- */
        mulsd   %xmm3, %xmm1
        pxor    %xmm0, %xmm0
        ucomisd %xmm0, %xmm1
        ja      .Lmono_ok
        /* <= 0 or NaN -> set to q0 */
        movsd   %xmm10, (%rax,%r13,8)
        movsd   %xmm10, (%rcx,%r13,8)
.Lmono_ok:

        incl    %r13d
        cmpl    $7, %r13d
        jl      .Lvar_loop

        pop     %rbx
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size ni_faceflux, .-ni_faceflux
        .section .note.GNU-stack,"",@progbits
