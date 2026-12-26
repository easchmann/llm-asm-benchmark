/*
 * ni_faceflux : x-direction face fluxes of a compressible-flow solver
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * q   : primitive state of cells -3..n+2, 7 doubles/cell
 *       (rho, u, v, w, p, gamma, eps),  q[7*(i+3)+v]
 * shock : shock[i+1] for cell i, 0 <= i+1 <= n+1
 * flux : face fluxes, flux[5*f + (mass,px,py,pz,E)], f = 0..n
 *
 * ----------------------------------------------------------------------
 * stack frame (everything relative to %rbp):
 *   -0x08 .. -0x28  saved rbx, r12, r13, r14, r15
 *   -0x30           H (integer flag: shock markers seen)
 *   -0x38           tiny
 *   -0x40           smalldens
 *   -0x48           smallpres
 *   -0x50           cvisc
 *   -0x58           fc
 *   -0x60           1-fc
 *   -0x68 .. -0x128 scratch S0..S24
 *        S0  -0x68 q0          S13 -0xD0 num-
 *        S1  -0x70 tau5        S14 -0xD8 den-
 *        S2  -0x78 t1          S15 -0xE0 delp
 *        S3  -0x80 t2          S16 -0xE8 NL
 *        S4  -0x88 t3          S17 -0xF0 NR
 *        S5  -0x90 P1          S18 -0xF8 q*
 *        S6  -0x98 P2          S19 -0x100 p*
 *        S7  -0xA0 P3          S20 -0x108 SL
 *        S8  -0xA8 M1          S21 -0x110 SR
 *        S9  -0xB0 M2          S22 -0x118 nu
 *        S10 -0xB8 M3          S23 -0x120 DL
 *        S11 -0xC0 num+        S24 -0x128 DR
 *        S12 -0xC8 den+
 *   -0x170  QL[0..6]  (cell A: q+)   QL[i] = -0x170+8i
 *   -0x1A8  QR[0..6]  (cell B: q-)   QR[i] = -0x1A8+8i
 *   -0x1D0  UL[0..4]                 UL[i] = -0x1D0+8i
 *   -0x1F8  UR[0..4]                 UR[i] = -0x1F8+8i
 *   -0x220  FL[0..4]                 FL[i] = -0x220+8i
 *   -0x248  FR[0..4]                 FR[i] = -0x248+8i
 *   -0x2C0  WA[0..4]                 WA[i] = -0x2C0+8i
 *   -0x2E8  WB[0..4]                 WB[i] = -0x2E8+8i
 *   -0x310  FOUT[0..4]               FOUT[i] = -0x310+8i
 * ------------------------------------------------------------------
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x2F8, %rsp

        movq    %rdi, %r12                      /* n       */
        movq    %rsi, %r13                      /* q       */
        movq    %rdx, %r14                      /* shock   */
        movq    %rcx, %r15                      /* hybrid  */
        movq    %r8,  %rbx                      /* flux    */
        movsd   %xmm0, -0x38(%rbp)              /* tiny    */
        movsd   %xmm1, -0x40(%rbp)              /* smalldens */
        movsd   %xmm2, -0x48(%rbp)              /* smallpres */
        movsd   %xmm3, -0x50(%rbp)              /* cvisc   */

        xorq    %r9, %r9                        /* f = 0 */

        /* ============================ faces f = 0..n ===================== */
.Lface:
        movq    %r9, %rax
        imulq   $56, %rax
        leaq    112(%r13,%rax), %r11            /* base of cell A = f-1 */

        /* loop over the two cells: cidx 0 -> A (store q+), 1 -> B (store q-) */
        xorq    %r8, %r8
.Lcell:
        movq    %r8, %rax
        imulq   $56, %rax
        leaq    (%r11,%rax), %r10               /* base of cell C */

        /* ------------------------- flattening factor --------------------- */
        movsd   88(%r10), %xmm0                 /* p(C+1) */
        subsd   -24(%r10), %xmm0                /* - p(C-1) */
        movsd   .Labs(%rip), %xmm9
        andpd   %xmm9, %xmm0
        movsd   %xmm0, -0xE0(%rbp)              /* delp */
        movsd   144(%r10), %xmm1                /* p(C+2) */
        subsd   -80(%r10), %xmm1                /* - p(C-2) */
        andpd   %xmm9, %xmm1
        maxsd   .Leta(%rip), %xmm1              /* max(eta, |..|) */
        divsd   %xmm1, %xmm0                    /* b */

        movsd   32(%r10), %xmm2                 /* p(C) */
        mulsd   40(%r10), %xmm2                 /* gamma(C) */
        movsd   -0xE0(%rbp), %xmm3
        divsd   %xmm2, %xmm3                    /* Z */

        movsd   .L085(%rip), %xmm4              /* 0.85 */
        subsd   %xmm0, %xmm4                    /* 0.85 - b */
        mulsd   .Lten(%rip), %xmm4              /* /(0.85-0.75) */
        maxsd   .Lzero(%rip), %xmm4
        minsd   .Lone(%rip), %xmm4              /* a */

        movsd   64(%r10), %xmm5                 /* u(C+1) */
        comisd  8(%r10), %xmm5                  /* u(C+1) ? u(C) */
        jae     .Lflat1
        movsd   .L075(%rip), %xmm5
        subsd   %xmm3, %xmm5                    /* 0.75 - Z */
        addsd   %xmm5, %xmm5                    /* /(0.75-0.25) */
        maxsd   .Lzero(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5
        maxsd   %xmm4, %xmm5
        movsd   %xmm5, -0x58(%rbp)              /* fc */
        jmp     .Lfldone
.Lflat1:
        movsd   .Lone(%rip), %xmm5
        movsd   %xmm5, -0x58(%rbp)              /* fc = 1 */
.Lfldone:
        movsd   .Lone(%rip), %xmm0
        subsd   -0x58(%rbp), %xmm0
        movsd   %xmm0, -0x60(%rbp)              /* 1 - fc */

        /* ------------------- WENO reconstruction of 7 vars ---------------- */
        xorq    %rax, %rax
.Lvar:
        movsd   -112(%r10,%rax), %xmm3          /* a = q(C-2) */
        movsd   -56(%r10,%rax), %xmm4           /* b = q(C-1) */
        movsd   (%r10,%rax), %xmm5              /* c = q(C)   */
        movsd   56(%r10,%rax), %xmm6            /* d = q(C+1) */
        movsd   112(%r10,%rax), %xmm7           /* e = q(C+2) */
        movsd   %xmm5, -0x68(%rbp)              /* q0 */

        /* beta1 */
        movsd   %xmm3, %xmm8
        addsd   %xmm5, %xmm8
        movsd   %xmm4, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8                    /* a+c-2b */
        movsd   %xmm3, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm9                   /* a+3c-4b */
        movsd   %xmm8, %xmm11
        mulsd   %xmm8, %xmm11
        mulsd   .L1312(%rip), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   %xmm9, %xmm12
        mulsd   .L025(%rip), %xmm12
        addsd   %xmm12, %xmm11

        /* beta2 */
        movsd   %xmm4, %xmm8
        addsd   %xmm6, %xmm8
        movsd   %xmm5, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8                    /* b+d-2c */
        movsd   %xmm4, %xmm9
        subsd   %xmm6, %xmm9                    /* b-d */
        movsd   %xmm8, %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   .L1312(%rip), %xmm12
        movsd   %xmm9, %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   .L025(%rip), %xmm13
        addsd   %xmm13, %xmm12

        /* beta3 */
        movsd   %xmm5, %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8                    /* c+e-2d */
        movsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm7, %xmm9                    /* 3c-4d+e */
        movsd   %xmm8, %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   .L1312(%rip), %xmm13
        movsd   %xmm9, %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   .L025(%rip), %xmm14
        addsd   %xmm14, %xmm13

        /* tau5 = |beta1 - beta3| */
        movsd   %xmm11, %xmm8
        subsd   %xmm13, %xmm8
        movsd   .Labs(%rip), %xmm9
        andpd   %xmm9, %xmm8
        movsd   %xmm8, -0x70(%rbp)

        /* t_k = 1 + tau5/(beta_k + 1e-36) */
        movsd   %xmm11, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x78(%rbp)             /* t1 */

        movsd   %xmm12, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x80(%rbp)             /* t2 */

        movsd   %xmm13, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x88(%rbp)             /* t3 */

        /* P stencils */
        movsd   %xmm3, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm4, %xmm9
        mulsd   .L76(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L116(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -0x90(%rbp)              /* P1 */

        movsd   %xmm4, %xmm8
        mulsd   .L16(%rip), %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L56(%rip), %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm6, %xmm8
        mulsd   .L13(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, -0x98(%rbp)              /* P2 */

        movsd   %xmm5, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L56(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm7, %xmm9
        mulsd   .L16(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, -0xA0(%rbp)              /* P3 */

        /* M stencils */
        movsd   %xmm3, %xmm8
        mulsd   .L16(%rip), %xmm8
        movsd   %xmm4, %xmm9
        mulsd   .L56(%rip), %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm5, %xmm8
        mulsd   .L13(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, -0xA8(%rbp)              /* M1 */

        movsd   %xmm4, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L56(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L16(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, -0xB0(%rbp)              /* M2 */

        movsd   %xmm5, %xmm8
        mulsd   .L116(%rip), %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L76(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm7, %xmm9
        mulsd   .L13(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -0xB8(%rbp)              /* M3 */

        /* plus weights: 0.1, 0.6, 0.3 */
        movsd   -0x78(%rbp), %xmm8
        mulsd   .L01(%rip), %xmm8
        movsd   -0x80(%rbp), %xmm9
        mulsd   .L06(%rip), %xmm9
        movsd   -0x88(%rbp), %xmm10
        mulsd   .L03(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   -0x90(%rbp), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   -0x98(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm10, %xmm12
        mulsd   -0xA0(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, -0xC0(%rbp)             /* num+ */
        movsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, -0xC8(%rbp)             /* den+ */

        /* minus weights: 0.3, 0.6, 0.1 */
        movsd   -0x78(%rbp), %xmm8
        mulsd   .L03(%rip), %xmm8
        movsd   -0x80(%rbp), %xmm9
        mulsd   .L06(%rip), %xmm9
        movsd   -0x88(%rbp), %xmm10
        mulsd   .L01(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   -0xA8(%rbp), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   -0xB0(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm10, %xmm12
        mulsd   -0xB8(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, -0xD0(%rbp)             /* num- */
        movsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, -0xD8(%rbp)             /* den- */

        /* q+ and q- */
        movsd   -0xC0(%rbp), %xmm12
        divsd   -0xC8(%rbp), %xmm12
        mulsd   -0x58(%rbp), %xmm12
        movsd   -0x68(%rbp), %xmm0
        mulsd   -0x60(%rbp), %xmm0              /* (1-fc)*q0 */
        addsd   %xmm0, %xmm12                   /* q+ */

        movsd   -0xD0(%rbp), %xmm13
        divsd   -0xD8(%rbp), %xmm13
        mulsd   -0x58(%rbp), %xmm13
        addsd   %xmm0, %xmm13                   /* q- */

        /* if (q+ - q0)(q0 - q-) <= 0 both become q0 */
        movsd   %xmm12, %xmm0
        subsd   -0x68(%rbp), %xmm0
        movsd   -0x68(%rbp), %xmm1
        subsd   %xmm13, %xmm1
        mulsd   %xmm1, %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jbe     .Ldrop
        testq   %r8, %r8
        jnz     .Lstm
        movsd   %xmm12, -0x170(%rbp,%rax)       /* QL[v] */
        jmp     .Lvarnext
.Lstm:
        movsd   %xmm13, -0x1A8(%rbp,%rax)       /* QR[v] */
        jmp     .Lvarnext
.Ldrop:
        testq   %r8, %r8
        jnz     .Lstm0
        movsd   -0x68(%rbp), %xmm0
        movsd   %xmm0, -0x170(%rbp,%rax)
        jmp     .Lvarnext
.Lstm0:
        movsd   -0x68(%rbp), %xmm0
        movsd   %xmm0, -0x1A8(%rbp,%rax)
.Lvarnext:
        addq    $8, %rax
        cmpq    $56, %rax
        jb      .Lvar

        addq    $1, %r8
        cmpq    $1, %r8
        jbe     .Lcell

        /* ---------------- shock markers of cells A and B ----------------- */
        movq    (%r14,%r9,8), %rax              /* shock[f]   */
        movq    8(%r14,%r9,8), %rcx             /* shock[f+1] */
        orq     %rcx, %rax
        movq    %rax, -0x30(%rbp)               /* H */

        /* ---------------- floor density and pressure --------------------- */
        movsd   -0x40(%rbp), %xmm0
        maxsd   -0x170(%rbp), %xmm0
        movsd   %xmm0, -0x170(%rbp)
        movsd   -0x48(%rbp), %xmm0
        maxsd   -0x150(%rbp), %xmm0
        movsd   %xmm0, -0x150(%rbp)
        movsd   -0x40(%rbp), %xmm0
        maxsd   -0x1A8(%rbp), %xmm0
        movsd   %xmm0, -0x1A8(%rbp)
        movsd   -0x48(%rbp), %xmm0
        maxsd   -0x188(%rbp), %xmm0
        movsd   %xmm0, -0x188(%rbp)

        /* ---------------- degenerate states -> zero Riemann flux --------- */
        movsd   -0x170(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x150(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x1A8(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x188(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux

        /* ------------------- U_L and F_L -------------------------------- */
        movsd   -0x170(%rbp), %xmm0
        movsd   %xmm0, -0x1D0(%rbp)             /* UL0 */
        mulsd   -0x168(%rbp), %xmm0
        movsd   %xmm0, -0x1C8(%rbp)             /* UL1 */
        movsd   %xmm0, -0x220(%rbp)             /* FL0 */
        movsd   -0x170(%rbp), %xmm0
        mulsd   -0x160(%rbp), %xmm0
        movsd   %xmm0, -0x1C0(%rbp)             /* UL2 */
        movsd   -0x1C8(%rbp), %xmm0
        mulsd   -0x160(%rbp), %xmm0
        movsd   %xmm0, -0x210(%rbp)             /* FL2 */
        movsd   -0x170(%rbp), %xmm0
        mulsd   -0x158(%rbp), %xmm0
        movsd   %xmm0, -0x1B8(%rbp)             /* UL3 */
        movsd   -0x1C8(%rbp), %xmm0
        mulsd   -0x158(%rbp), %xmm0
        movsd   %xmm0, -0x208(%rbp)             /* FL3 */

        movsd   -0x168(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -0x160(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -0x158(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   -0x170(%rbp), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   -0x140(%rbp), %xmm0             /* + epsL */
        movsd   %xmm0, -0x1B0(%rbp)             /* UL4 = EL */

        movsd   -0x1C8(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        addsd   -0x150(%rbp), %xmm1
        movsd   %xmm1, -0x218(%rbp)             /* FL1 */
        movsd   %xmm0, %xmm1
        addsd   -0x150(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        movsd   %xmm1, -0x200(%rbp)             /* FL4 */

        /* ------------------- U_R and F_R -------------------------------- */
        movsd   -0x1A8(%rbp), %xmm0
        movsd   %xmm0, -0x1F8(%rbp)             /* UR0 */
        mulsd   -0x1A0(%rbp), %xmm0
        movsd   %xmm0, -0x1F0(%rbp)             /* UR1 */
        movsd   %xmm0, -0x248(%rbp)             /* FR0 */
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x198(%rbp), %xmm0
        movsd   %xmm0, -0x1E8(%rbp)             /* UR2 */
        movsd   -0x1F0(%rbp), %xmm0
        mulsd   -0x198(%rbp), %xmm0
        movsd   %xmm0, -0x238(%rbp)             /* FR2 */
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x190(%rbp), %xmm0
        movsd   %xmm0, -0x1E0(%rbp)             /* UR3 */
        movsd   -0x1F0(%rbp), %xmm0
        mulsd   -0x190(%rbp), %xmm0
        movsd   %xmm0, -0x230(%rbp)             /* FR3 */

        movsd   -0x1A0(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -0x198(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -0x190(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   -0x1A8(%rbp), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   -0x178(%rbp), %xmm0             /* + epsR */
        movsd   %xmm0, -0x1D8(%rbp)             /* UR4 = ER */

        movsd   -0x1F0(%rbp), %xmm1
        mulsd   -0x1A0(%rbp), %xmm1
        addsd   -0x188(%rbp), %xmm1
        movsd   %xmm1, -0x240(%rbp)             /* FR1 */
        movsd   %xmm0, %xmm1
        addsd   -0x188(%rbp), %xmm1
        mulsd   -0x1A0(%rbp), %xmm1
        movsd   %xmm1, -0x228(%rbp)             /* FR4 */

        /* ---------------- signal speeds -------------------------------- */
        movsd   -0x148(%rbp), %xmm0
        mulsd   -0x150(%rbp), %xmm0
        divsd   -0x170(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0                   /* cL */
        movsd   -0x180(%rbp), %xmm1
        mulsd   -0x188(%rbp), %xmm1
        divsd   -0x1A8(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1                   /* cR */

        movsd   -0x168(%rbp), %xmm2
        subsd   %xmm0, %xmm2
        movsd   -0x1A0(%rbp), %xmm3
        subsd   %xmm1, %xmm3
        movsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, -0x108(%rbp)             /* SL */

        movsd   -0x168(%rbp), %xmm2
        addsd   %xmm0, %xmm2
        movsd   -0x1A0(%rbp), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm2, %xmm4
        maxsd   %xmm3, %xmm4
        movsd   %xmm4, -0x110(%rbp)             /* SR */

        /* N_L = SL - uL ,  N_R = SR - uR */
        movsd   -0x108(%rbp), %xmm6
        subsd   -0x168(%rbp), %xmm6
        movsd   %xmm6, -0xE8(%rbp)
        movsd   -0x110(%rbp), %xmm7
        subsd   -0x1A0(%rbp), %xmm7
        movsd   %xmm7, -0xF0(%rbp)

        /* q* */
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x1A0(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x170(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        addsd   -0x150(%rbp), %xmm0
        subsd   -0x188(%rbp), %xmm0
        movsd   -0x1A8(%rbp), %xmm2
        mulsd   %xmm7, %xmm2
        movsd   -0x170(%rbp), %xmm3
        mulsd   %xmm6, %xmm3
        subsd   %xmm3, %xmm2
        divsd   %xmm2, %xmm0
        movsd   %xmm0, -0xF8(%rbp)              /* q* */

        /* D_L = SL - q* ,  D_R = SR - q* */
        movsd   -0x108(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -0x120(%rbp)
        movsd   -0x110(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -0x128(%rbp)

        /* p* = rhoL*N_L*(q* - uL) + pL */
        movsd   %xmm0, %xmm1
        subsd   -0x168(%rbp), %xmm1
        mulsd   -0x170(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        addsd   -0x150(%rbp), %xmm1
        movsd   %xmm1, -0x100(%rbp)

        /* ------------------- flux selection ----------------------------- */
        xorq    %rcx, %rcx
        testq   %r15, %r15
        je      .L_start_choice
        cmpq    $0, -0x30(%rbp)
        je      .L_start_choice
        movq    $1, %rcx                        /* hybrid flux applies */
.L_start_choice:
        testq   %rcx, %rcx
        jne     .Lhyb_choice

        /* standard Riemann (HLLC) selection */
        movsd   -0x108(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselL
        movsd   -0xF8(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselLs
        movsd   -0x110(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselRs
        jmp     .LselR

.Lhyb_choice:
        movsd   -0x108(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        ja      .LselL
        movsd   -0x110(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jb      .LselR
        jmp     .Lselmix

        /* F = F_L */
.LselL:
        movsd   -0x220(%rbp), %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   -0x218(%rbp), %xmm0
        movsd   %xmm0, -0x308(%rbp)
        movsd   -0x210(%rbp), %xmm0
        movsd   %xmm0, -0x300(%rbp)
        movsd   -0x208(%rbp), %xmm0
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   -0x200(%rbp), %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

        /* F = F_R */
.LselR:
        movsd   -0x248(%rbp), %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   -0x240(%rbp), %xmm0
        movsd   %xmm0, -0x308(%rbp)
        movsd   -0x238(%rbp), %xmm0
        movsd   %xmm0, -0x300(%rbp)
        movsd   -0x230(%rbp), %xmm0
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   -0x228(%rbp), %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

        /* F = F_L + SL (U*_L - U_L) */
.LselLs:
        movsd   -0x170(%rbp), %xmm1
        mulsd   -0xE8(%rbp), %xmm1
        divsd   -0x120(%rbp), %xmm1             /* base = rhoL NL / DL */

        movsd   %xmm1, %xmm2
        subsd   -0x1D0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x220(%rbp), %xmm2
        movsd   %xmm2, -0x310(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0xF8(%rbp), %xmm2
        subsd   -0x1C8(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x218(%rbp), %xmm2
        movsd   %xmm2, -0x308(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x160(%rbp), %xmm2
        subsd   -0x1C0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x210(%rbp), %xmm2
        movsd   %xmm2, -0x300(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x158(%rbp), %xmm2
        subsd   -0x1B8(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x208(%rbp), %xmm2
        movsd   %xmm2, -0x2F8(%rbp)

        movsd   -0x1B0(%rbp), %xmm2
        mulsd   -0xE8(%rbp), %xmm2              /* EL * NL */
        movsd   -0x100(%rbp), %xmm3
        mulsd   -0xF8(%rbp), %xmm3              /* p* q* */
        addsd   %xmm3, %xmm2
        movsd   -0x150(%rbp), %xmm3
        mulsd   -0x168(%rbp), %xmm3             /* pL uL */
        subsd   %xmm3, %xmm2
        divsd   -0x120(%rbp), %xmm2
        subsd   -0x1B0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x200(%rbp), %xmm2
        movsd   %xmm2, -0x2F0(%rbp)
        jmp     .Lvisc

        /* F = F_R + SR (U*_R - U_R) */
.LselRs:
        movsd   -0x1A8(%rbp), %xmm1
        mulsd   -0xF0(%rbp), %xmm1
        divsd   -0x128(%rbp), %xmm1             /* base = rhoR NR / DR */

        movsd   %xmm1, %xmm2
        subsd   -0x1F8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x248(%rbp), %xmm2
        movsd   %xmm2, -0x310(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0xF8(%rbp), %xmm2
        subsd   -0x1F0(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x240(%rbp), %xmm2
        movsd   %xmm2, -0x308(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x198(%rbp), %xmm2
        subsd   -0x1E8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x238(%rbp), %xmm2
        movsd   %xmm2, -0x300(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x190(%rbp), %xmm2
        subsd   -0x1E0(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x230(%rbp), %xmm2
        movsd   %xmm2, -0x2F8(%rbp)

        movsd   -0x1D8(%rbp), %xmm2
        mulsd   -0xF0(%rbp), %xmm2              /* ER * NR */
        movsd   -0x100(%rbp), %xmm3
        mulsd   -0xF8(%rbp), %xmm3              /* p* q* */
        addsd   %xmm3, %xmm2
        movsd   -0x188(%rbp), %xmm3
        mulsd   -0x1A0(%rbp), %xmm3             /* pR uR */
        subsd   %xmm3, %xmm2
        divsd   -0x128(%rbp), %xmm2
        subsd   -0x1D8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x228(%rbp), %xmm2
        movsd   %xmm2, -0x2F0(%rbp)
        jmp     .Lvisc

        /* hybrid (HLLE) flux */
.Lselmix:
        movsd   -0x110(%rbp), %xmm7             /* SR */
        movsd   -0x108(%rbp), %xmm6             /* SL */
        movsd   %xmm7, %xmm5
        subsd   %xmm6, %xmm5                    /* SR - SL */
        movsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm8                    /* SR*SL */

        movsd   -0x220(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x248(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1F8(%rbp), %xmm1
        subsd   -0x1D0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x310(%rbp)

        movsd   -0x218(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x240(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1F0(%rbp), %xmm1
        subsd   -0x1C8(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x308(%rbp)

        movsd   -0x210(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x238(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1E8(%rbp), %xmm1
        subsd   -0x1C0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x300(%rbp)

        movsd   -0x208(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x230(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1E0(%rbp), %xmm1
        subsd   -0x1B8(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x2F8(%rbp)

        movsd   -0x200(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x228(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1D8(%rbp), %xmm1
        subsd   -0x1B0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

        /* zero Riemann flux */
.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   %xmm0, -0x308(%rbp)
        movsd   %xmm0, -0x300(%rbp)
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   %xmm0, -0x2F0(%rbp)

        /* ------------- artificial viscosity and final write ------------- */
.Lvisc:
        movq    %r9, %rax
        imulq   $56, %rax
        leaq    112(%r13,%rax), %r10            /* base of cell A */
        leaq    56(%r10), %r11                  /* base of cell B */

        /* W_A */
        movsd   (%r10), %xmm0
        movsd   %xmm0, -0x2C0(%rbp)
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, -0x2B8(%rbp)
        movsd   (%r10), %xmm0
        mulsd   16(%r10), %xmm0
        movsd   %xmm0, -0x2B0(%rbp)
        movsd   (%r10), %xmm0
        mulsd   24(%r10), %xmm0
        movsd   %xmm0, -0x2A8(%rbp)
        movsd   8(%r10), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%r10), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r10), %xmm0
        movsd   %xmm0, -0x2A0(%rbp)

        /* W_B */
        movsd   (%r11), %xmm0
        movsd   %xmm0, -0x2E8(%rbp)
        mulsd   8(%r11), %xmm0
        movsd   %xmm0, -0x2E0(%rbp)
        movsd   (%r11), %xmm0
        mulsd   16(%r11), %xmm0
        movsd   %xmm0, -0x2D8(%rbp)
        movsd   (%r11), %xmm0
        mulsd   24(%r11), %xmm0
        movsd   %xmm0, -0x2D0(%rbp)
        movsd   8(%r11), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%r11), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r11), %xmm0
        movsd   %xmm0, -0x2C8(%rbp)

        /* nu = cvisc * max(uA - uB, 0) */
        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        maxsd   .Lzero(%rip), %xmm0
        mulsd   -0x50(%rbp), %xmm0
        movsd   %xmm0, -0x118(%rbp)

        /* flux[5f+i] = FOUT[i] + nu (WA[i] - WB[i]) */
        movq    %r9, %rax
        imulq   $40, %rax
        leaq    (%rbx,%rax), %r10
        xorq    %rdx, %rdx
.Lout:
        movsd   -0x310(%rbp,%rdx), %xmm0
        movsd   -0x2C0(%rbp,%rdx), %xmm1
        subsd   -0x2E8(%rbp,%rdx), %xmm1
        mulsd   -0x118(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r10,%rdx)
        addq    $8, %rdx
        cmpq    $40, %rdx
        jb      .Lout

        /* next face */
        incq    %r9
        cmpq    %r12, %r9
        jle     .Lface

        /* ------------------------------ epilogue ------------------------ */
        addq    $0x2F8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .p2align 3
.Lzero: .double 0.0
.Lone:  .double 1.0
.Lhalf: .double 0.5
.L025:  .double 0.25
.L085:  .double 0.85
.L075:  .double 0.75
.Lten:  .double 10.0
.L01:   .double 0.1
.L06:   .double 0.6
.L03:   .double 0.3
.L1312: .double 1.09166666666666666667          /* 13/12 */
.L13:   .double 0.33333333333333333333          /* 1/3   */
.L56:   .double 0.83333333333333333333          /* 5/6   */
.L76:   .double 1.16666666666666666667          /* 7/6   */
.L116:  .double 1.83333333333333333333          /* 11/6  */
.L16:   .double 0.16666666666666666667          /* 1/6   */
.Leta:  .double 1.0e-99
.L1em36:.double 1.0e-36
.Labs:  .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
