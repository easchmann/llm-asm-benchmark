/*  spark_riemann -- HLLC Riemann solver with an HLLE shock switch
 *
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux);
 *
 *  x86-64  System V ABI  GNU assembler (AT&T syntax)
 *
 *  Face f (0..n):
 *      left  state L = qp of cell f-1  -> base + 7*f
 *      right state R = qm of cell f    -> base + 7*(f+1)
 *      shock flags   = shock[f] (cell f-1), shock[f+1] (cell f)
 *      flux output   = flux[5*f + v]
 *  state offsets: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eps
 *
 *  scratch (offsets from %rsp):
 *      0x00 c_L   0x08 c_R   0x10 S_L   0x18 S_R
 *      0x20 N_L   0x28 N_R   0x30 q*    0x38 p*
 *      0x40 S_s   0x48 N_s   0x50 D
 *      0x68 rho   0x70 u     0x78 v     0x80 w    0x88 p
 *      0x90 E
 *      0x98 S_R-S_L   0xa0 S_R*S_L   0xa8 E_L   0xb0 E_R   0xf8 tiny
 */

        .text

        /* E = 0.5*rho*(u*u+v*v+w*w) + eps of state at base -> slot(%rsp)
           clobbers xmm0, xmm1 */
        .macro  ECALC base, slot
        vmovsd  8(\base), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  16(\base), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  24(\base), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  0(\base), %xmm1
        vmulsd  .LC0(%rip), %xmm1, %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  48(\base), %xmm0, %xmm0
        vmovsd  %xmm0, \slot(%rsp)
        .endm

        /* HLLE combination for one component:
           in  xmm0=F_L  xmm2=U_L  xmm1=F_R  xmm3=U_R
           out slot(%r9) = (S_R F_L - S_L F_R + S_R S_L (U_R-U_L)) / (S_R-S_L) */
        .macro  HCOMB slot
        vmovsd  0x18(%rsp), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4           /* S_R*F_L */
        vmovsd  0x10(%rsp), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5           /* S_L*F_R */
        vsubsd  %xmm5, %xmm4, %xmm4
        vsubsd  %xmm2, %xmm3, %xmm3           /* U_R - U_L */
        vmulsd  0xa0(%rsp), %xmm3, %xmm3      /* S_R*S_L*(U_R-U_L) */
        vaddsd  %xmm3, %xmm4, %xmm4
        vdivsd  0x98(%rsp), %xmm4, %xmm4      /* / (S_R-S_L) */
        vmovsd  %xmm4, \slot(%r9)
        .endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        /* rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux */
        subq    $0x100, %rsp
        vmovsd  %xmm0, 0xf8(%rsp)              /* tau = tiny */
        addq    $1, %rdi                       /* number of faces = n+1 */
        addq    $56, %rsi                      /* right state base */

        .p2align 4
.Lloop:

        /* ---- reject tiny densities / pressures ---- */
        vxorpd  %xmm0, %xmm0, %xmm0            /* 0.0 */
        vmovsd  0xf8(%rsp), %xmm1              /* tau */

        vmovsd  0(%rdx), %xmm2                 /* rho_L */
        ucomisd %xmm0, %xmm2
        jbe     .LrhoLok
        ucomisd %xmm1, %xmm2
        jb      .Lzero
.LrhoLok:
        vmovsd  32(%rdx), %xmm2                /* p_L */
        ucomisd %xmm0, %xmm2
        jbe     .LpLok
        ucomisd %xmm1, %xmm2
        jb      .Lzero
.LpLok:
        vmovsd  0(%rsi), %xmm2                 /* rho_R */
        ucomisd %xmm0, %xmm2
        jbe     .LrhoRok
        ucomisd %xmm1, %xmm2
        jb      .Lzero
.LrhoRok:
        vmovsd  32(%rsi), %xmm2                /* p_R */
        ucomisd %xmm0, %xmm2
        jbe     .LpRok
        ucomisd %xmm1, %xmm2
        jb      .Lzero
.LpRok:

        /* ---- sound speeds ---- */
        vmovsd  32(%rdx), %xmm0
        vmulsd  40(%rdx), %xmm0, %xmm0         /* gamma_L*p_L */
        vdivsd  0(%rdx), %xmm0, %xmm0          /* /rho_L      */
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0x00(%rsp)              /* c_L */

        vmovsd  32(%rsi), %xmm0
        vmulsd  40(%rsi), %xmm0, %xmm0
        vdivsd  0(%rsi), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0x08(%rsp)              /* c_R */

        /* ---- signal speeds ---- */
        vmovsd  8(%rdx), %xmm0                 /* u_L */
        vsubsd  0x00(%rsp), %xmm0, %xmm0       /* u_L - c_L */
        vmovsd  8(%rsi), %xmm1                 /* u_R */
        vsubsd  0x08(%rsp), %xmm1, %xmm1       /* u_R - c_R */
        vminsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 0x10(%rsp)              /* S_L */

        vmovsd  8(%rdx), %xmm0
        vaddsd  0x00(%rsp), %xmm0, %xmm0       /* u_L + c_L */
        vmovsd  8(%rsi), %xmm1
        vaddsd  0x08(%rsp), %xmm1, %xmm1       /* u_R + c_R */
        vmaxsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 0x18(%rsp)              /* S_R */

        /* ---- solver selection ---- */
        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jz      .Lhllc

/* ============================== HLLE ============================== */
.Lhlle:
        vxorpd  %xmm3, %xmm3, %xmm3
        vmovsd  0x10(%rsp), %xmm0              /* S_L */
        ucomisd %xmm3, %xmm0
        ja      .Lwrite_FL                     /* S_L > 0 -> F_L */
        vmovsd  0x18(%rsp), %xmm1              /* S_R */
        ucomisd %xmm3, %xmm1
        jb      .Lwrite_FR                     /* S_R < 0 -> F_R */

        vmovsd  0x18(%rsp), %xmm7
        vsubsd  0x10(%rsp), %xmm7, %xmm7       /* S_R - S_L */
        vmovsd  %xmm7, 0x98(%rsp)
        vmovsd  0x18(%rsp), %xmm7
        vmulsd  0x10(%rsp), %xmm7, %xmm7       /* S_R * S_L */
        vmovsd  %xmm7, 0xa0(%rsp)

        ECALC   %rdx, 0xa8                     /* E_L */
        ECALC   %rsi, 0xb0                     /* E_R */

        /* component 0: mass */
        vmovsd  0(%rdx), %xmm2
        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0          /* F_L */
        vmovsd  0(%rsi), %xmm3
        vmovsd  8(%rsi), %xmm1
        vmulsd  0(%rsi), %xmm1, %xmm1          /* F_R */
        HCOMB   0

        /* component 1: x-momentum */
        vmovsd  8(%rdx), %xmm2
        vmulsd  0(%rdx), %xmm2, %xmm2          /* U_L */
        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  8(%rdx), %xmm0, %xmm0
        vaddsd  32(%rdx), %xmm0, %xmm0         /* F_L */
        vmovsd  8(%rsi), %xmm3
        vmulsd  0(%rsi), %xmm3, %xmm3          /* U_R */
        vmovsd  8(%rsi), %xmm1
        vmulsd  0(%rsi), %xmm1, %xmm1
        vmulsd  8(%rsi), %xmm1, %xmm1
        vaddsd  32(%rsi), %xmm1, %xmm1         /* F_R */
        HCOMB   8

        /* component 2: y-momentum */
        vmovsd  16(%rdx), %xmm2
        vmulsd  0(%rdx), %xmm2, %xmm2          /* U_L */
        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  16(%rdx), %xmm0, %xmm0         /* F_L */
        vmovsd  16(%rsi), %xmm3
        vmulsd  0(%rsi), %xmm3, %xmm3          /* U_R */
        vmovsd  8(%rsi), %xmm1
        vmulsd  0(%rsi), %xmm1, %xmm1
        vmulsd  16(%rsi), %xmm1, %xmm1         /* F_R */
        HCOMB   16

        /* component 3: z-momentum */
        vmovsd  24(%rdx), %xmm2
        vmulsd  0(%rdx), %xmm2, %xmm2          /* U_L */
        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  24(%rdx), %xmm0, %xmm0         /* F_L */
        vmovsd  24(%rsi), %xmm3
        vmulsd  0(%rsi), %xmm3, %xmm3          /* U_R */
        vmovsd  8(%rsi), %xmm1
        vmulsd  0(%rsi), %xmm1, %xmm1
        vmulsd  24(%rsi), %xmm1, %xmm1         /* F_R */
        HCOMB   24

        /* component 4: energy */
        vmovsd  0xa8(%rsp), %xmm2              /* U_L = E_L */
        vmovsd  0xa8(%rsp), %xmm0
        vaddsd  32(%rdx), %xmm0, %xmm0
        vmulsd  8(%rdx), %xmm0, %xmm0          /* F_L */
        vmovsd  0xb0(%rsp), %xmm3              /* U_R = E_R */
        vmovsd  0xb0(%rsp), %xmm1
        vaddsd  32(%rsi), %xmm1, %xmm1
        vmulsd  8(%rsi), %xmm1, %xmm1          /* F_R */
        HCOMB   32
        jmp     .Lnext

/* ============================== HLLC ============================== */
.Lhllc:
        vxorpd  %xmm3, %xmm3, %xmm3
        vmovsd  0x10(%rsp), %xmm0              /* S_L */
        ucomisd %xmm3, %xmm0
        jae     .Lwrite_FL                     /* S_L >= 0 -> F_L */

        /* N_L = S_L - u_L ,  N_R = S_R - u_R */
        vmovsd  0x10(%rsp), %xmm0
        vsubsd  8(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 0x20(%rsp)
        vmovsd  0x18(%rsp), %xmm1
        vsubsd  8(%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, 0x28(%rsp)

        /* rho_R u_R N_R   and   rho_L u_L N_L */
        vmovsd  0(%rsi), %xmm2
        vmulsd  8(%rsi), %xmm2, %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  0(%rdx), %xmm3
        vmulsd  8(%rdx), %xmm3, %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3

        /* numer = rho_R u_R N_R - rho_L u_L N_L + p_L - p_R */
        vsubsd  %xmm3, %xmm2, %xmm4
        vaddsd  32(%rdx), %xmm4, %xmm4
        vsubsd  32(%rsi), %xmm4, %xmm4

        /* denom = rho_R N_R - rho_L N_L */
        vmovsd  0(%rsi), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  0(%rdx), %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5

        vdivsd  %xmm5, %xmm4, %xmm4            /* q* */
        vmovsd  %xmm4, 0x30(%rsp)

        /* p* = rho_L N_L (q* - u_L) + p_L */
        vmovsd  0x30(%rsp), %xmm7
        vsubsd  8(%rdx), %xmm7, %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  32(%rdx), %xmm7, %xmm7
        vmovsd  %xmm7, 0x38(%rsp)

        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  0x30(%rsp), %xmm4
        ucomisd %xmm0, %xmm4
        jae     .LstarL                        /* q* >= 0 */
        vmovsd  0x18(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lwrite_FR                     /* S_R < 0 -> F_R */

.LstarR:
        movq    %rsi, %rax
        vmovsd  0x18(%rsp), %xmm0
        vmovsd  %xmm0, 0x40(%rsp)              /* S_s = S_R */
        vmovsd  0x28(%rsp), %xmm0
        vmovsd  %xmm0, 0x48(%rsp)              /* N_s = N_R */
        jmp     .Lstar

.LstarL:
        movq    %rdx, %rax
        vmovsd  0x10(%rsp), %xmm0
        vmovsd  %xmm0, 0x40(%rsp)              /* S_s = S_L */
        vmovsd  0x20(%rsp), %xmm0
        vmovsd  %xmm0, 0x48(%rsp)              /* N_s = N_L */

.Lstar:
        /* D = S_s - q* */
        vmovsd  0x40(%rsp), %xmm7
        vsubsd  0x30(%rsp), %xmm7, %xmm7
        vmovsd  %xmm7, 0x50(%rsp)

        /* grab the state values of the star side */
        vmovsd  0(%rax), %xmm0
        vmovsd  %xmm0, 0x68(%rsp)              /* rho */
        vmovsd  8(%rax), %xmm0
        vmovsd  %xmm0, 0x70(%rsp)              /* u   */
        vmovsd  16(%rax), %xmm0
        vmovsd  %xmm0, 0x78(%rsp)              /* v   */
        vmovsd  24(%rax), %xmm0
        vmovsd  %xmm0, 0x80(%rsp)              /* w   */
        vmovsd  32(%rax), %xmm0
        vmovsd  %xmm0, 0x88(%rsp)              /* p   */
        ECALC   %rax, 0x90                     /* E   */

        /* mass flux: rho*u + S*(rho*N/D - rho) */
        vmovsd  0x68(%rsp), %xmm0
        vmulsd  0x48(%rsp), %xmm0, %xmm0
        vdivsd  0x50(%rsp), %xmm0, %xmm0       /* rho*N/D */
        vsubsd  0x68(%rsp), %xmm0, %xmm0
        vmulsd  0x40(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x70(%rsp), %xmm1, %xmm1       /* rho*u */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r9)

        /* x-momentum flux: rho*u*u + p + S*(rho*N/D*q* - rho*u) */
        vmovsd  0x68(%rsp), %xmm0
        vmulsd  0x48(%rsp), %xmm0, %xmm0
        vdivsd  0x50(%rsp), %xmm0, %xmm0
        vmulsd  0x30(%rsp), %xmm0, %xmm0       /* rho*N/D*q* */
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x70(%rsp), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  0x40(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm2
        vmulsd  0x70(%rsp), %xmm2, %xmm2
        vmulsd  0x70(%rsp), %xmm2, %xmm2       /* rho*u*u */
        vaddsd  0x88(%rsp), %xmm2, %xmm2       /* + p */
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r9)

        /* y-momentum flux: rho*u*v + S*(rho*v*N/D - rho*v) */
        vmovsd  0x68(%rsp), %xmm0
        vmulsd  0x78(%rsp), %xmm0, %xmm0
        vmulsd  0x48(%rsp), %xmm0, %xmm0
        vdivsd  0x50(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x78(%rsp), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  0x40(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x70(%rsp), %xmm1, %xmm1
        vmulsd  0x78(%rsp), %xmm1, %xmm1       /* rho*u*v */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 16(%r9)

        /* z-momentum flux: rho*u*w + S*(rho*w*N/D - rho*w) */
        vmovsd  0x68(%rsp), %xmm0
        vmulsd  0x80(%rsp), %xmm0, %xmm0
        vmulsd  0x48(%rsp), %xmm0, %xmm0
        vdivsd  0x50(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x80(%rsp), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  0x40(%rsp), %xmm0, %xmm0
        vmovsd  0x68(%rsp), %xmm1
        vmulsd  0x70(%rsp), %xmm1, %xmm1
        vmulsd  0x80(%rsp), %xmm1, %xmm1       /* rho*u*w */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 24(%r9)

        /* energy flux: (E+p)*u + S*((E*N + p**q* - p*u)/D - E) */
        vmovsd  0x90(%rsp), %xmm0
        vmulsd  0x48(%rsp), %xmm0, %xmm0       /* E*N */
        vmovsd  0x38(%rsp), %xmm1
        vmulsd  0x30(%rsp), %xmm1, %xmm1       /* p**q* */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  0x88(%rsp), %xmm2
        vmulsd  0x70(%rsp), %xmm2, %xmm2       /* p*u */
        vsubsd  %xmm2, %xmm0, %xmm0
        vdivsd  0x50(%rsp), %xmm0, %xmm0
        vsubsd  0x90(%rsp), %xmm0, %xmm0
        vmulsd  0x40(%rsp), %xmm0, %xmm0
        vmovsd  0x90(%rsp), %xmm3
        vaddsd  0x88(%rsp), %xmm3, %xmm3       /* E + p */
        vmulsd  0x70(%rsp), %xmm3, %xmm3       /* (E+p)*u */
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, 32(%r9)
        jmp     .Lnext

/* --------------------------- write F_L --------------------------- */
.Lwrite_FL:
        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)                  /* rho*u */

        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  8(%rdx), %xmm0, %xmm0
        vaddsd  32(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r9)                  /* rho*u*u + p */

        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  16(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r9)                 /* rho*u*v */

        vmovsd  8(%rdx), %xmm0
        vmulsd  0(%rdx), %xmm0, %xmm0
        vmulsd  24(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r9)                 /* rho*u*w */

        ECALC   %rdx, 0xa8
        vmovsd  0xa8(%rsp), %xmm0
        vaddsd  32(%rdx), %xmm0, %xmm0         /* E + p */
        vmulsd  8(%rdx), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r9)                 /* (E+p)*u */
        jmp     .Lnext

/* --------------------------- write F_R --------------------------- */
.Lwrite_FR:
        vmovsd  8(%rsi), %xmm0
        vmulsd  0(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)

        vmovsd  8(%rsi), %xmm0
        vmulsd  0(%rsi), %xmm0, %xmm0
        vmulsd  8(%rsi), %xmm0, %xmm0
        vaddsd  32(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r9)

        vmovsd  8(%rsi), %xmm0
        vmulsd  0(%rsi), %xmm0, %xmm0
        vmulsd  16(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r9)

        vmovsd  8(%rsi), %xmm0
        vmulsd  0(%rsi), %xmm0, %xmm0
        vmulsd  24(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r9)

        ECALC   %rsi, 0xb0
        vmovsd  0xb0(%rsp), %xmm0
        vaddsd  32(%rsi), %xmm0, %xmm0
        vmulsd  8(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r9)
        jmp     .Lnext

/* ------------------------- zero flux case ------------------------ */
.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)
        vmovsd  %xmm0, 8(%r9)
        vmovsd  %xmm0, 16(%r9)
        vmovsd  %xmm0, 24(%r9)
        vmovsd  %xmm0, 32(%r9)

.Lnext:
        addq    $56, %rsi                      /* next right state */
        addq    $56, %rdx                      /* next left  state */
        addq    $8, %rcx                       /* next shock flag  */
        addq    $40, %r9                       /* next flux face   */
        decq    %rdi
        jnz     .Lloop

        addq    $0x100, %rsp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.LC0:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
