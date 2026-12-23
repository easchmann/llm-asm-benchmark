/* ni_faceflux.S -- x86-64 Linux, AT&T syntax, SSE2 only
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * Face fluxes of a compressible-flow solver: 5th-order WENO reconstruction
 * with flattening, HLLC (or HLL when hybrid && shocked) Riemann solve, plus
 * artificial viscosity from the unreconstructed neighbour cells.
 */

        .section .rodata
        .align 16
.LCabsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 8
.LChalf:    .double 0.5
.LCone:     .double 1.0
.LCthree:   .double 3.0
.LCfour:    .double 4.0
.LCthird:   .double 0.333333333333333333333333333333
.LC7_6:     .double 1.166666666666666666666666666667
.LC11_6:    .double 1.833333333333333333333333333333
.LC1_6:     .double 0.166666666666666666666666666667
.LC5_6:     .double 0.833333333333333333333333333333
.LC13_12:   .double 1.083333333333333333333333333333
.LCquarter: .double 0.25
.LCeps36:   .double 1.0e-36
.LCeta99:   .double 1.0e-99
.LC085:     .double 0.85
.LC010:     .double 0.1
.LC075:     .double 0.75
.LC050:     .double 0.5
.LCg1:      .double 0.1
.LCg2:      .double 0.6
.LCg3:      .double 0.3

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---------------- frame slots, %rbp relative ---------------- */
        .set S_N,     -8
        .set S_QB,    -16        /* &q[cell 0, var 0]            */
        .set S_SHK,   -24        /* &shock[1]  (== cell 0)       */
        .set S_FLUX,  -32
        .set S_HYB,   -40
        .set S_TINY,  -48
        .set S_SDENS, -56
        .set S_SPRES, -64
        .set S_CVISC, -72
        .set S_F,     -80        /* current face index           */
        .set S_T2,    -104
        .set S_T3,    -112
        .set S_CELL,  -136
        .set S_DST,   -144
        .set S_DIR,   -152       /* 0 = plus state, 1 = minus    */
        .set S_FLAT,  -160
        .set S_VL,    -232       /* 7 doubles                    */
        .set S_VR,    -296       /* 7 doubles                    */
        .set S_FLX_L, -352       /* 5 doubles                    */
        .set S_FLX_R, -400
        .set S_U_L,   -448
        .set S_U_R,   -496
        .set S_US_L,  -544
        .set S_US_R,  -592
        .set S_SL,    -600
        .set S_SR,    -608
        .set S_QST,   -616
        .set S_PST,   -624
        .set S_RP,    -632
        .set S_B1,    -648
        .set S_B2,    -656
        .set S_B3,    -664
        .set S_Q0,    -680

ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1024, %rsp

        movq    %rdi, S_N(%rbp)
        leaq    168(%rsi), %rax         /* 21 doubles == cell 0 */
        movq    %rax, S_QB(%rbp)
        leaq    8(%rdx), %rax           /* &shock[1] */
        movq    %rax, S_SHK(%rbp)
        movq    %r8,  S_FLUX(%rbp)
        movq    %rcx, S_HYB(%rbp)
        movsd   %xmm0, S_TINY(%rbp)
        movsd   %xmm1, S_SDENS(%rbp)
        movsd   %xmm2, S_SPRES(%rbp)
        movsd   %xmm3, S_CVISC(%rbp)
        movq    $0, S_F(%rbp)

/* ===================== loop over faces f = 0 .. n ==================== */
.Lfaceloop:
        /* V_L = Q+ of cell f-1 */
        movq    S_F(%rbp), %rax
        decq    %rax
        movq    %rax, S_CELL(%rbp)
        leaq    S_VL(%rbp), %rax
        movq    %rax, S_DST(%rbp)
        movq    $0, S_DIR(%rbp)
        call    .Lrecon

        /* V_R = Q- of cell f */
        movq    S_F(%rbp), %rax
        movq    %rax, S_CELL(%rbp)
        leaq    S_VR(%rbp), %rax
        movq    %rax, S_DST(%rbp)
        movq    $1, S_DIR(%rbp)
        call    .Lrecon

        /* density / pressure floors */
        movsd   S_SDENS(%rbp), %xmm0
        movsd   S_VL+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+0(%rbp)
        movsd   S_VR+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+0(%rbp)
        movsd   S_SPRES(%rbp), %xmm0
        movsd   S_VL+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+32(%rbp)
        movsd   S_VR+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+32(%rbp)

        /* zero Riemann flux if (0 < rho < tiny) or (0 < p < tiny) */
        movsd   S_TINY(%rbp), %xmm7
        xorpd   %xmm6, %xmm6
        movsd   S_VL+0(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lzf1
        ucomisd %xmm7, %xmm0
        jb      .Lzeroflux
.Lzf1:  movsd   S_VL+32(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lzf2
        ucomisd %xmm7, %xmm0
        jb      .Lzeroflux
.Lzf2:  movsd   S_VR+0(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lzf3
        ucomisd %xmm7, %xmm0
        jb      .Lzeroflux
.Lzf3:  movsd   S_VR+32(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lnonzero
        ucomisd %xmm7, %xmm0
        jb      .Lzeroflux

.Lnonzero:
        /* sound speeds c = sqrt(gamma p / rho) */
        movsd   S_VL+40(%rbp), %xmm0
        mulsd   S_VL+32(%rbp), %xmm0
        divsd   S_VL+0(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   S_VR+40(%rbp), %xmm1
        mulsd   S_VR+32(%rbp), %xmm1
        divsd   S_VR+0(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1

        /* S_L = min(uL-cL, uR-cR),  S_R = max(uL+cL, uR+cR) */
        movsd   S_VL+8(%rbp), %xmm2
        movsd   S_VR+8(%rbp), %xmm3
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, S_SL(%rbp)
        movapd  %xmm2, %xmm4
        addsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        addsd   %xmm1, %xmm5
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, S_SR(%rbp)

        /* conserved states and physical fluxes */
        leaq    S_VL(%rbp), %rsi
        leaq    S_U_L(%rbp), %rdi
        leaq    S_FLX_L(%rbp), %rdx
        call    .Lmakeuf
        leaq    S_VR(%rbp), %rsi
        leaq    S_U_R(%rbp), %rdi
        leaq    S_FLX_R(%rbp), %rdx
        call    .Lmakeuf

        /* N_L = S_L - u_L,  N_R = S_R - u_R */
        movsd   S_SL(%rbp), %xmm0
        subsd   S_VL+8(%rbp), %xmm0
        movsd   %xmm0, S_T2(%rbp)
        movsd   S_SR(%rbp), %xmm1
        subsd   S_VR+8(%rbp), %xmm1
        movsd   %xmm1, S_T3(%rbp)

        /* q* = (rhoR uR NR - rhoL uL NL + pL - pR)/(rhoR NR - rhoL NL) */
        movsd   S_VR+0(%rbp), %xmm2
        mulsd   S_VR+8(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   S_VL+0(%rbp), %xmm3
        mulsd   S_VL+8(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        addsd   S_VL+32(%rbp), %xmm2
        subsd   S_VR+32(%rbp), %xmm2
        movsd   S_VR+0(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   S_VL+0(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, S_QST(%rbp)

        /* p* = rhoL NL (q* - uL) + pL */
        movsd   S_VL+0(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        subsd   S_VL+8(%rbp), %xmm6
        mulsd   %xmm6, %xmm5
        addsd   S_VL+32(%rbp), %xmm5
        movsd   %xmm5, S_PST(%rbp)

        /* star states */
        leaq    S_VL(%rbp), %rsi
        leaq    S_US_L(%rbp), %rdi
        movsd   S_SL(%rbp), %xmm1
        movsd   S_T2(%rbp), %xmm2
        movsd   S_U_L+32(%rbp), %xmm3
        call    .Lmakeustar
        leaq    S_VR(%rbp), %rsi
        leaq    S_US_R(%rbp), %rdi
        movsd   S_SR(%rbp), %xmm1
        movsd   S_T3(%rbp), %xmm2
        movsd   S_U_R+32(%rbp), %xmm3
        call    .Lmakeustar

        /* hybrid HLL branch if requested and either cell is shocked */
        movq    S_HYB(%rbp), %rax
        testq   %rax, %rax
        jz      .Lhllc
        movq    S_SHK(%rbp), %rcx
        movq    S_F(%rbp), %rax
        movq    -8(%rcx,%rax,8), %rdx
        orq     (%rcx,%rax,8), %rdx
        testq   %rdx, %rdx
        jz      .Lhllc

/* ------------------------------- HLL -------------------------------- */
        xorpd   %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        ja      .Luse_FL                /* S_L > 0 */
        movsd   S_SR(%rbp), %xmm1
        ucomisd %xmm6, %xmm1
        jb      .Luse_FR                /* S_R < 0 */
        movsd   S_SL(%rbp), %xmm2
        movsd   S_SR(%rbp), %xmm3
        movapd  %xmm3, %xmm4
        subsd   %xmm2, %xmm4            /* S_R - S_L */
        movapd  %xmm3, %xmm5
        mulsd   %xmm2, %xmm5            /* S_R S_L   */
        xorq    %rcx, %rcx
.Lhllv:
        movsd   S_FLX_L(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   S_FLX_R(%rbp,%rcx,8), %xmm1
        mulsd   %xmm2, %xmm1
        subsd   %xmm1, %xmm0
        movsd   S_U_R(%rbp,%rcx,8), %xmm1
        subsd   S_U_L(%rbp,%rcx,8), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, S_US_L(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhllv
        leaq    S_US_L(%rbp), %rsi
        jmp     .Lhaveflux

/* ------------------------------- HLLC ------------------------------- */
.Lhllc:
        xorpd   %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jae     .Luse_FL                /* S_L >= 0 */
        movsd   S_QST(%rbp), %xmm1
        ucomisd %xmm6, %xmm1
        jb      .Lhllc_r                /* q* < 0 */
        movsd   S_SL(%rbp), %xmm5
        xorq    %rcx, %rcx
.Lhllc_lv:
        movsd   S_US_L(%rbp,%rcx,8), %xmm0
        subsd   S_U_L(%rbp,%rcx,8), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   S_FLX_L(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_US_R(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhllc_lv
        leaq    S_US_R(%rbp), %rsi
        jmp     .Lhaveflux

.Lhllc_r:
        xorpd   %xmm6, %xmm6
        movsd   S_SR(%rbp), %xmm1
        ucomisd %xmm6, %xmm1
        jb      .Luse_FR                /* S_R < 0 */
        movsd   S_SR(%rbp), %xmm5
        xorq    %rcx, %rcx
.Lhllc_rv:
        movsd   S_US_R(%rbp,%rcx,8), %xmm0
        subsd   S_U_R(%rbp,%rcx,8), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   S_FLX_R(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_US_L(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhllc_rv
        leaq    S_US_L(%rbp), %rsi
        jmp     .Lhaveflux

.Luse_FL:
        leaq    S_FLX_L(%rbp), %rsi
        jmp     .Lhaveflux
.Luse_FR:
        leaq    S_FLX_R(%rbp), %rsi
        jmp     .Lhaveflux

.Lzeroflux:
        leaq    S_US_L(%rbp), %rsi
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rsi)
        movsd   %xmm0, 8(%rsi)
        movsd   %xmm0, 16(%rsi)
        movsd   %xmm0, 24(%rsi)
        movsd   %xmm0, 32(%rsi)

/* ------------- artificial viscosity and store to flux[] ------------- */
.Lhaveflux:
        movq    S_FLUX(%rbp), %rdi
        movq    S_F(%rbp), %rax
        leaq    (%rax,%rax,4), %rax     /* 5*f */
        leaq    (%rdi,%rax,8), %rdi

        movq    S_QB(%rbp), %r9
        movq    S_F(%rbp), %rax
        imulq   $56, %rax, %rdx
        leaq    (%r9,%rdx), %r11        /* cell B = f   */
        leaq    -56(%r11), %r10         /* cell A = f-1 */

        /* nu = cvisc * max(uA - uB, 0) */
        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   S_CVISC(%rbp), %xmm0

        /* mass */
        movsd   0(%rsi), %xmm2
        movsd   0(%r10), %xmm3
        subsd   0(%r11), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 0(%rdi)

        /* x-momentum */
        movsd   8(%rsi), %xmm2
        movsd   0(%r10), %xmm3
        mulsd   8(%r10), %xmm3
        movsd   0(%r11), %xmm4
        mulsd   8(%r11), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 8(%rdi)

        /* y-, z-momentum: no viscous contribution */
        movsd   16(%rsi), %xmm2
        movsd   %xmm2, 16(%rdi)
        movsd   24(%rsi), %xmm2
        movsd   %xmm2, 24(%rdi)

        /* energy */
        movsd   0(%r10), %xmm3
        movsd   8(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   %xmm4, %xmm3
        mulsd   .LChalf(%rip), %xmm3
        addsd   48(%r10), %xmm3

        movsd   0(%r11), %xmm6
        movsd   8(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   %xmm4, %xmm6
        mulsd   .LChalf(%rip), %xmm6
        addsd   48(%r11), %xmm6

        subsd   %xmm6, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   32(%rsi), %xmm3
        movsd   %xmm3, 32(%rdi)

        movq    S_F(%rbp), %rax
        incq    %rax
        movq    %rax, S_F(%rbp)
        cmpq    S_N(%rbp), %rax
        jle     .Lfaceloop

        addq    $1024, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* =====================================================================
   .Lmakeuf : conserved state U (5 slots) and physical flux F (5 slots)
   in : %rsi = V[7], %rdi = U out, %rdx = F out
   ===================================================================== */
.Lmakeuf:
        movsd   0(%rsi), %xmm0          /* rho */
        movsd   8(%rsi), %xmm1          /* u   */
        movsd   16(%rsi), %xmm2         /* v   */
        movsd   24(%rsi), %xmm3         /* w   */
        movsd   32(%rsi), %xmm4         /* p   */
        movsd   48(%rsi), %xmm5         /* eps */

        movapd  %xmm1, %xmm6
        mulsd   %xmm6, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .LChalf(%rip), %xmm6
        addsd   %xmm5, %xmm6            /* E */

        movsd   %xmm0, 0(%rdi)
        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7            /* rho u */
        movsd   %xmm7, 8(%rdi)
        xorpd   %xmm5, %xmm5
        movsd   %xmm5, 16(%rdi)
        movsd   %xmm5, 24(%rdi)
        movsd   %xmm6, 32(%rdi)

        movsd   %xmm7, 0(%rdx)
        movapd  %xmm7, %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 8(%rdx)
        movapd  %xmm7, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 16(%rdx)
        movapd  %xmm7, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 24(%rdx)
        movapd  %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 32(%rdx)
        ret

/* =====================================================================
   .Lmakeustar : U* for one side
   in : %rsi = V[7], %rdi = out[5], %xmm1 = S_s, %xmm2 = N_s, %xmm3 = E_s
        q* and p* taken from the frame
   ===================================================================== */
.Lmakeustar:
        movsd   S_QST(%rbp), %xmm4
        movapd  %xmm1, %xmm5
        subsd   %xmm4, %xmm5            /* D = S - q* */
        movsd   0(%rsi), %xmm6
        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        divsd   %xmm5, %xmm7            /* rho N / D */
        movsd   %xmm7, 0(%rdi)
        movapd  %xmm7, %xmm0
        mulsd   %xmm4, %xmm0
        movsd   %xmm0, 8(%rdi)
        movapd  %xmm7, %xmm0
        mulsd   16(%rsi), %xmm0
        movsd   %xmm0, 16(%rdi)
        movapd  %xmm7, %xmm0
        mulsd   24(%rsi), %xmm0
        movsd   %xmm0, 24(%rdi)
        movapd  %xmm3, %xmm0
        mulsd   %xmm2, %xmm0            /* E N */
        movsd   S_PST(%rbp), %xmm7
        mulsd   %xmm4, %xmm7            /* p* q* */
        addsd   %xmm7, %xmm0
        movsd   32(%rsi), %xmm7
        mulsd   8(%rsi), %xmm7          /* p u */
        subsd   %xmm7, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, 32(%rdi)
        ret

/* =====================================================================
   .Lrecon : WENO reconstruction of one cell, all 7 variables.
   frame in : S_CELL (cell index), S_DST (out ptr), S_DIR (0 = +, 1 = -)
   ===================================================================== */
.Lrecon:
        movq    S_QB(%rbp), %r9
        movq    S_CELL(%rbp), %rax
        imulq   $56, %rax, %rax
        addq    %rax, %r9
        movq    %r9, S_RP(%rbp)

        /* ---------------- flattening factor ---------------- */
        movsd   88(%r9), %xmm0          /* p_{C+1} */
        subsd   -24(%r9), %xmm0         /* p_{C-1} */
        andpd   .LCabsmask(%rip), %xmm0 /* dp */
        movapd  %xmm0, %xmm4
        movsd   144(%r9), %xmm1         /* p_{C+2} */
        subsd   -80(%r9), %xmm1         /* p_{C-2} */
        andpd   .LCabsmask(%rip), %xmm1
        maxsd   .LCeta99(%rip), %xmm1
        movapd  %xmm4, %xmm2
        divsd   %xmm1, %xmm2            /* b */
        movsd   40(%r9), %xmm3          /* gamma */
        mulsd   32(%r9), %xmm3          /* gamma p */
        movapd  %xmm4, %xmm5
        divsd   %xmm3, %xmm5            /* Z */
        movsd   .LC085(%rip), %xmm6
        subsd   %xmm2, %xmm6
        divsd   .LC010(%rip), %xmm6
        minsd   .LCone(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6            /* a */
        movsd   64(%r9), %xmm0          /* u_{C+1} */
        ucomisd 8(%r9), %xmm0           /* vs u_C  */
        jae     .Lflat_one
        movsd   .LC075(%rip), %xmm1
        subsd   %xmm5, %xmm1
        divsd   .LC050(%rip), %xmm1
        minsd   .LCone(%rip), %xmm1
        maxsd   %xmm6, %xmm1
        movsd   %xmm1, S_FLAT(%rbp)
        jmp     .Lflat_done
.Lflat_one:
        movsd   .LCone(%rip), %xmm1
        movsd   %xmm1, S_FLAT(%rbp)
.Lflat_done:

        /* ---------------- per-variable loop ---------------- */
        xorq    %r8, %r8
.Lvarloop:
        movq    S_RP(%rbp), %r9
        leaq    (%r9,%r8,8), %r10

        movsd   -112(%r10), %xmm8       /* q_{-2} */
        movsd   -56(%r10),  %xmm9       /* q_{-1} */
        movsd   0(%r10),    %xmm10      /* q_0    */
        movsd   56(%r10),   %xmm11      /* q_{+1} */
        movsd   112(%r10),  %xmm12      /* q_{+2} */
        movsd   %xmm10, S_Q0(%rbp)

        /* beta1 */
        movapd  %xmm8, %xmm0
        movapd  %xmm9, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm10, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC13_12(%rip), %xmm0
        movapd  %xmm8, %xmm1
        movapd  %xmm9, %xmm2
        mulsd   .LCfour(%rip), %xmm2
        subsd   %xmm2, %xmm1
        movapd  %xmm10, %xmm2
        mulsd   .LCthree(%rip), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LCquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, S_B1(%rbp)

        /* beta2 */
        movapd  %xmm9, %xmm0
        movapd  %xmm10, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm11, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC13_12(%rip), %xmm0
        movapd  %xmm9, %xmm1
        subsd   %xmm11, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LCquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, S_B2(%rbp)

        /* beta3 */
        movapd  %xmm10, %xmm0
        movapd  %xmm11, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm12, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC13_12(%rip), %xmm0
        movapd  %xmm10, %xmm1
        mulsd   .LCthree(%rip), %xmm1
        movapd  %xmm11, %xmm2
        mulsd   .LCfour(%rip), %xmm2
        subsd   %xmm2, %xmm1
        addsd   %xmm12, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LCquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, S_B3(%rbp)

        /* tau5 = |beta1 - beta3| */
        movsd   S_B1(%rbp), %xmm0
        subsd   S_B3(%rbp), %xmm0
        andpd   .LCabsmask(%rip), %xmm0

        /* r_k = 1 + tau5/(beta_k + 1e-36) */
        movsd   .LCeps36(%rip), %xmm7
        movsd   S_B1(%rbp), %xmm1
        addsd   %xmm7, %xmm1
        movapd  %xmm0, %xmm13
        divsd   %xmm1, %xmm13
        addsd   .LCone(%rip), %xmm13
        movsd   S_B2(%rbp), %xmm1
        addsd   %xmm7, %xmm1
        movapd  %xmm0, %xmm14
        divsd   %xmm1, %xmm14
        addsd   .LCone(%rip), %xmm14
        movsd   S_B3(%rbp), %xmm1
        addsd   %xmm7, %xmm1
        movapd  %xmm0, %xmm15
        divsd   %xmm1, %xmm15
        addsd   .LCone(%rip), %xmm15

        movq    S_DIR(%rbp), %rax
        testq   %rax, %rax
        jnz     .Lrecon_minus

/* ---- requested side is "+" : stencils P, g = (0.1,0.6,0.3) ---- */
        movapd  %xmm13, %xmm0
        mulsd   .LCg1(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LCg2(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LCg3(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2

        movapd  %xmm8, %xmm4
        mulsd   .LCthird(%rip), %xmm4
        movapd  %xmm9, %xmm5
        mulsd   .LC7_6(%rip), %xmm5
        subsd   %xmm5, %xmm4
        movapd  %xmm10, %xmm5
        mulsd   .LC11_6(%rip), %xmm5
        addsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4

        movapd  %xmm9, %xmm5
        mulsd   .LC1_6(%rip), %xmm5
        movapd  %xmm10, %xmm6
        mulsd   .LC5_6(%rip), %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm11, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        addsd   %xmm5, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm4

        movapd  %xmm10, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        movapd  %xmm11, %xmm6
        mulsd   .LC5_6(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm12, %xmm6
        mulsd   .LC1_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        jmp     .Lrecon_blend

/* ---- requested side is "-" : stencils M, g = (0.3,0.6,0.1) ---- */
.Lrecon_minus:
        movapd  %xmm13, %xmm0
        mulsd   .LCg3(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LCg2(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LCg1(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2

        movapd  %xmm8, %xmm4
        mulsd   .LC1_6(%rip), %xmm4
        movapd  %xmm9, %xmm5
        mulsd   .LC5_6(%rip), %xmm5
        subsd   %xmm4, %xmm5
        movapd  %xmm10, %xmm4
        mulsd   .LCthird(%rip), %xmm4
        addsd   %xmm4, %xmm5
        movapd  %xmm5, %xmm4
        mulsd   %xmm0, %xmm4

        movapd  %xmm9, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        movapd  %xmm10, %xmm6
        mulsd   .LC5_6(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm11, %xmm6
        mulsd   .LC1_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm4

        movapd  %xmm10, %xmm5
        mulsd   .LC11_6(%rip), %xmm5
        movapd  %xmm11, %xmm6
        mulsd   .LC7_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm12, %xmm6
        mulsd   .LCthird(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4

/* ---- flatten blend of the requested side ---- */
.Lrecon_blend:
        movsd   S_FLAT(%rbp), %xmm6
        mulsd   %xmm6, %xmm4
        movsd   .LCone(%rip), %xmm5
        subsd   %xmm6, %xmm5
        mulsd   S_Q0(%rbp), %xmm5
        addsd   %xmm5, %xmm4            /* requested value */

/* ---- the opposite side is needed for the monotonicity test ---- */
        movq    S_DIR(%rbp), %rax
        testq   %rax, %rax
        jnz     .Lother_plus

        /* other = "-" */
        movapd  %xmm13, %xmm0
        mulsd   .LCg3(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LCg2(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LCg1(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2

        movapd  %xmm8, %xmm7
        mulsd   .LC1_6(%rip), %xmm7
        movapd  %xmm9, %xmm5
        mulsd   .LC5_6(%rip), %xmm5
        subsd   %xmm7, %xmm5
        movapd  %xmm10, %xmm7
        mulsd   .LCthird(%rip), %xmm7
        addsd   %xmm7, %xmm5
        mulsd   %xmm0, %xmm5
        movapd  %xmm5, %xmm3

        movapd  %xmm9, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        movapd  %xmm10, %xmm7
        mulsd   .LC5_6(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movapd  %xmm11, %xmm7
        mulsd   .LC1_6(%rip), %xmm7
        subsd   %xmm7, %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm3

        movapd  %xmm10, %xmm5
        mulsd   .LC11_6(%rip), %xmm5
        movapd  %xmm11, %xmm7
        mulsd   .LC7_6(%rip), %xmm7
        subsd   %xmm7, %xmm5
        movapd  %xmm12, %xmm7
        mulsd   .LCthird(%rip), %xmm7
        addsd   %xmm7, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm3
        jmp     .Lother_blend

.Lother_plus:
        /* other = "+" */
        movapd  %xmm13, %xmm0
        mulsd   .LCg1(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LCg2(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LCg3(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2

        movapd  %xmm8, %xmm3
        mulsd   .LCthird(%rip), %xmm3
        movapd  %xmm9, %xmm5
        mulsd   .LC7_6(%rip), %xmm5
        subsd   %xmm5, %xmm3
        movapd  %xmm10, %xmm5
        mulsd   .LC11_6(%rip), %xmm5
        addsd   %xmm5, %xmm3
        mulsd   %xmm0, %xmm3

        movapd  %xmm9, %xmm5
        mulsd   .LC1_6(%rip), %xmm5
        movapd  %xmm10, %xmm7
        mulsd   .LC5_6(%rip), %xmm7
        subsd   %xmm5, %xmm7
        movapd  %xmm11, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm3

        movapd  %xmm10, %xmm5
        mulsd   .LCthird(%rip), %xmm5
        movapd  %xmm11, %xmm7
        mulsd   .LC5_6(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movapd  %xmm12, %xmm7
        mulsd   .LC1_6(%rip), %xmm7
        subsd   %xmm7, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm3

.Lother_blend:
        movsd   S_FLAT(%rbp), %xmm6
        mulsd   %xmm6, %xmm3
        movsd   .LCone(%rip), %xmm5
        subsd   %xmm6, %xmm5
        mulsd   S_Q0(%rbp), %xmm5
        addsd   %xmm5, %xmm3            /* opposite value */

        /* if (q+ - q0)*(q0 - q-) <= 0 then both collapse to q0 */
        movq    S_DIR(%rbp), %rax
        movsd   S_Q0(%rbp), %xmm7
        testq   %rax, %rax
        jnz     .Lmono_minus
        movapd  %xmm4, %xmm0            /* q+ */
        subsd   %xmm7, %xmm0
        movapd  %xmm7, %xmm1
        subsd   %xmm3, %xmm1            /* q0 - q- */
        jmp     .Lmono_test
.Lmono_minus:
        movapd  %xmm3, %xmm0            /* q+ */
        subsd   %xmm7, %xmm0
        movapd  %xmm7, %xmm1
        subsd   %xmm4, %xmm1            /* q0 - q- */
.Lmono_test:
        mulsd   %xmm1, %xmm0
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        ja      .Lmono_ok
        movapd  %xmm7, %xmm4
.Lmono_ok:
        movq    S_DST(%rbp), %rdi
        movsd   %xmm4, (%rdi,%r8,8)

        incq    %r8
        cmpq    $7, %r8
        jb      .Lvarloop
        ret

        .size   ni_faceflux, .-ni_faceflux
        .section .note.GNU-stack,"",@progbits
