/* spark_riemann: HLLC/HLLE Riemann solver
   void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   x86-64 System V, GNU as, AT&T syntax, SSE2/AVX (no AVX-512).
*/

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* ---- stack frame layout (relative to %rbp) ----
   left state scalars
   -8   rhoL      -16  uL      -24  vL     -32  wL
   -40  pL        -48  EL      -56  cL
   right state scalars
   -64  rhoR      -72  uR      -80  vR     -88  wR
   -96  pR        -104 ER      -112 cR
   wave speeds
   -120 SL        -128 SR
   physical fluxes (5 each)
   -160 .. -128-8 : FL[0..4]  at -136,-144,-152,-160,-168
   FR[0..4] at -176,-184,-192,-200,-208
   conserved
   UL[0..4] at -216,-224,-232,-240,-248
   UR[0..4] at -256,-264,-272,-280,-288
   scratch
   -296 tiny
*/

#define rhoL   -8(%rbp)
#define uL    -16(%rbp)
#define vL    -24(%rbp)
#define wL    -32(%rbp)
#define pL    -40(%rbp)
#define EL    -48(%rbp)
#define cL    -56(%rbp)

#define rhoR  -64(%rbp)
#define uR    -72(%rbp)
#define vR    -80(%rbp)
#define wR    -88(%rbp)
#define pR    -96(%rbp)
#define ER   -104(%rbp)
#define cR   -112(%rbp)

#define SLv  -120(%rbp)
#define SRv  -128(%rbp)

#define FL0  -136(%rbp)
#define FL1  -144(%rbp)
#define FL2  -152(%rbp)
#define FL3  -160(%rbp)
#define FL4  -168(%rbp)

#define FR0  -176(%rbp)
#define FR1  -184(%rbp)
#define FR2  -192(%rbp)
#define FR3  -200(%rbp)
#define FR4  -208(%rbp)

#define UL0  -216(%rbp)
#define UL1  -224(%rbp)
#define UL2  -232(%rbp)
#define UL3  -240(%rbp)
#define UL4  -248(%rbp)

#define UR0  -256(%rbp)
#define UR1  -264(%rbp)
#define UR2  -272(%rbp)
#define UR3  -280(%rbp)
#define UR4  -288(%rbp)

#define TINY -296(%rbp)

spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $320, %rsp

        /* save tiny */
        vmovsd  %xmm0, TINY

        mov     %rdx, %r12              /* r12 = qp  -> left state of face 0 */
        lea     56(%rsi), %r13          /* r13 = qm+56 -> right state of face 0 */
        mov     %rcx, %rbx              /* rbx = shock, shock[f] at (rbx) */
        mov     %r9, %r14               /* r14 = flux out */
        lea     1(%rdi), %r15           /* r15 = n+1 faces remaining */
        mov     %r8, %r10               /* r10 = hybrid */

.Lface_loop:
        /* ================= load and validate ================= */
        vmovsd  0(%r12), %xmm1          /* rhoL */
        vmovsd  32(%r12), %xmm2         /* pL   */
        vmovsd  0(%r13), %xmm3          /* rhoR */
        vmovsd  32(%r13), %xmm4         /* pR   */

        vmovsd  TINY, %xmm0
        vcmpltsd %xmm0, %xmm1, %xmm5
        vcmpltsd %xmm0, %xmm2, %xmm6
        vorpd   %xmm6, %xmm5, %xmm5
        vcmpltsd %xmm0, %xmm3, %xmm6
        vorpd   %xmm6, %xmm5, %xmm5
        vcmpltsd %xmm0, %xmm4, %xmm6
        vorpd   %xmm6, %xmm5, %xmm5
        vmovmskpd %xmm5, %eax
        test    $1, %eax
        jnz     .Lzero_flux

        /* ---------------- left state ---------------- */
        vmovsd  %xmm1, rhoL
        vmovsd  %xmm2, pL
        vmovsd  8(%r12), %xmm6          /* uL */
        vmovsd  16(%r12), %xmm7         /* vL */
        vmovsd  24(%r12), %xmm8         /* wL */
        vmovsd  %xmm6, uL
        vmovsd  %xmm7, vL
        vmovsd  %xmm8, wL

        /* cL = sqrt(gL*pL/rhoL) */
        vmovsd  40(%r12), %xmm9         /* gL */
        vmulsd  %xmm2, %xmm9, %xmm9
        vdivsd  %xmm1, %xmm9, %xmm9
        vsqrtsd %xmm9, %xmm9, %xmm9
        vmovsd  %xmm9, cL

        /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eiL */
        vmulsd  %xmm6, %xmm6, %xmm10
        vmulsd  %xmm7, %xmm7, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm8, %xmm8, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmovsd  .LC_half(%rip), %xmm11
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  48(%r12), %xmm10, %xmm10        /* EL */
        vmovsd  %xmm10, EL

        /* UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
        vmovsd  %xmm1, UL0
        vmulsd  %xmm1, %xmm6, %xmm12            /* rhoL*uL */
        vmovsd  %xmm12, UL1
        vmulsd  %xmm1, %xmm7, %xmm13
        vmovsd  %xmm13, UL2
        vmulsd  %xmm1, %xmm8, %xmm14
        vmovsd  %xmm14, UL3
        vmovsd  %xmm10, UL4

        /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
        vmovsd  %xmm12, FL0
        vmulsd  %xmm6, %xmm12, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, FL1
        vmulsd  %xmm7, %xmm12, %xmm0
        vmovsd  %xmm0, FL2
        vmulsd  %xmm8, %xmm12, %xmm0
        vmovsd  %xmm0, FL3
        vaddsd  %xmm2, %xmm10, %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, FL4

        /* ---------------- right state ---------------- */
        vmovsd  %xmm3, rhoR
        vmovsd  %xmm4, pR
        vmovsd  8(%r13), %xmm6          /* uR */
        vmovsd  16(%r13), %xmm7         /* vR */
        vmovsd  24(%r13), %xmm8         /* wR */
        vmovsd  %xmm6, uR
        vmovsd  %xmm7, vR
        vmovsd  %xmm8, wR

        vmovsd  40(%r13), %xmm9         /* gR */
        vmulsd  %xmm4, %xmm9, %xmm9
        vdivsd  %xmm3, %xmm9, %xmm9
        vsqrtsd %xmm9, %xmm9, %xmm9
        vmovsd  %xmm9, cR

        vmulsd  %xmm6, %xmm6, %xmm10
        vmulsd  %xmm7, %xmm7, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm8, %xmm8, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm3, %xmm10, %xmm10
        vmovsd  .LC_half(%rip), %xmm11
        vmulsd  %xmm11, %xmm10, %xmm10
        vaddsd  48(%r13), %xmm10, %xmm10        /* ER */
        vmovsd  %xmm10, ER

        vmovsd  %xmm3, UR0
        vmulsd  %xmm3, %xmm6, %xmm12            /* rhoR*uR */
        vmovsd  %xmm12, UR1
        vmulsd  %xmm3, %xmm7, %xmm13
        vmovsd  %xmm13, UR2
        vmulsd  %xmm3, %xmm8, %xmm14
        vmovsd  %xmm14, UR3
        vmovsd  %xmm10, UR4

        vmovsd  %xmm12, FR0
        vmulsd  %xmm6, %xmm12, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, FR1
        vmulsd  %xmm7, %xmm12, %xmm0
        vmovsd  %xmm0, FR2
        vmulsd  %xmm8, %xmm12, %xmm0
        vmovsd  %xmm0, FR3
        vaddsd  %xmm4, %xmm10, %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, FR4

        /* ---------------- wave speeds (Davis) ---------------- */
        /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
        vmovsd  uL, %xmm0
        vmovsd  cL, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm2             /* uL-cL */
        vaddsd  %xmm1, %xmm0, %xmm3             /* uL+cL */
        vmovsd  uR, %xmm0
        vmovsd  cR, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm4             /* uR-cR */
        vaddsd  %xmm1, %xmm0, %xmm5             /* uR+cR */
        vminsd  %xmm4, %xmm2, %xmm2
        vmaxsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm2, SLv
        vmovsd  %xmm3, SRv

        /* ---------------- choose solver ---------------- */
        test    %r10, %r10
        jz      .Lhllc
        mov     0(%rbx), %rax           /* shock[f]   (cell f-1) */
        or      8(%rbx), %rax           /* shock[f+1] (cell f)   */
        test    %rax, %rax
        jnz     .Lhlle

/* ======================= HLLC ======================= */
.Lhllc:
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  SLv, %xmm0
        vcmpnltsd %xmm15, %xmm0, %xmm1          /* SL >= 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lflux_left

        vmovsd  SRv, %xmm1
        vcmpltsd %xmm15, %xmm1, %xmm2           /* SR < 0 */
        vmovmskpd %xmm2, %eax
        test    $1, %eax
        jnz     .Lflux_right

        /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
                / (rhoR*(SR-uR) - rhoL*(SL-uL))                */
        vmovsd  SRv, %xmm2
        vsubsd  uR, %xmm2, %xmm2                /* SR-uR */
        vmovsd  SLv, %xmm3
        vsubsd  uL, %xmm3, %xmm3                /* SL-uL */

        vmovsd  rhoR, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4             /* rhoR*(SR-uR)  = dR */
        vmovsd  rhoL, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5             /* rhoL*(SL-uL)  = dL */

        vmovsd  uR, %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6             /* rhoR*uR*(SR-uR) */
        vmovsd  uL, %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7             /* rhoL*uL*(SL-uL) */
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  pL, %xmm6, %xmm6
        vsubsd  pR, %xmm6, %xmm6                /* numerator */
        vsubsd  %xmm5, %xmm4, %xmm8             /* denominator */
        vdivsd  %xmm8, %xmm6, %xmm6             /* qs */

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL  = dL*(qs-uL)+pL */
        vmovsd  %xmm6, %xmm9, %xmm9
        vsubsd  uL, %xmm6, %xmm9
        vmulsd  %xmm5, %xmm9, %xmm9
        vaddsd  pL, %xmm9, %xmm9                /* ps */

        /* select side: qs >= 0 -> left/SL ; else -> right/SR  (SR>=0 here) */
        vcmpnltsd %xmm15, %xmm6, %xmm10
        vmovmskpd %xmm10, %eax
        test    $1, %eax
        jnz     .Lstar_left

        /* ---- right star ---- */
        vmovsd  SRv, %xmm11                     /* S  */
        vmovsd  rhoR, %xmm12                    /* rho */
        vmovsd  uR, %xmm13                      /* u  */
        vmovsd  vR, %xmm14
        vmovsd  pR, %xmm0
        /* r = (S-u)/(S-qs) */
        vsubsd  %xmm13, %xmm11, %xmm1           /* S-u */
        vsubsd  %xmm6, %xmm11, %xmm2            /* S-qs */
        vdivsd  %xmm2, %xmm1, %xmm1             /* r */
        /* energy extra: (ps*qs - p*u)/(S-qs) */
        vmulsd  %xmm6, %xmm9, %xmm3             /* ps*qs */
        vmulsd  %xmm13, %xmm0, %xmm4            /* p*u */
        vsubsd  %xmm4, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3             /* eterm */

        /* star0 = rho*r */
        vmulsd  %xmm1, %xmm12, %xmm4
        /* flux0 = FR0 + S*(star0 - UR0) */
        vsubsd  UR0, %xmm4, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FR0, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r14)
        /* star1 = rho*r*qs */
        vmulsd  %xmm6, %xmm4, %xmm5
        vsubsd  UR1, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FR1, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r14)
        /* star2 = rho*v*r */
        vmovsd  rhoR, %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  UR2, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FR2, %xmm5, %xmm5
        vmovsd  %xmm5, 16(%r14)
        /* star3 = rho*w*r */
        vmovsd  rhoR, %xmm5
        vmulsd  wR, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  UR3, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FR3, %xmm5, %xmm5
        vmovsd  %xmm5, 24(%r14)
        /* star4 = E*r + eterm */
        vmovsd  ER, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vsubsd  UR4, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FR4, %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r14)
        jmp     .Lnext

.Lstar_left:
        vmovsd  SLv, %xmm11                     /* S  */
        vmovsd  rhoL, %xmm12
        vmovsd  uL, %xmm13
        vmovsd  vL, %xmm14
        vmovsd  pL, %xmm0
        vsubsd  %xmm13, %xmm11, %xmm1           /* S-u */
        vsubsd  %xmm6, %xmm11, %xmm2            /* S-qs */
        vdivsd  %xmm2, %xmm1, %xmm1             /* r */
        vmulsd  %xmm6, %xmm9, %xmm3             /* ps*qs */
        vmulsd  %xmm13, %xmm0, %xmm4            /* p*u */
        vsubsd  %xmm4, %xmm3, %xmm3
        vdivsd  %xmm2, %xmm3, %xmm3             /* eterm */

        vmulsd  %xmm1, %xmm12, %xmm4            /* rho*r */
        vsubsd  UL0, %xmm4, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FL0, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r14)

        vmulsd  %xmm6, %xmm4, %xmm5
        vsubsd  UL1, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FL1, %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r14)

        vmovsd  rhoL, %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  UL2, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FL2, %xmm5, %xmm5
        vmovsd  %xmm5, 16(%r14)

        vmovsd  rhoL, %xmm5
        vmulsd  wL, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  UL3, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FL3, %xmm5, %xmm5
        vmovsd  %xmm5, 24(%r14)

        vmovsd  EL, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vsubsd  UL4, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm5, %xmm5
        vaddsd  FL4, %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r14)
        jmp     .Lnext

/* ======================= HLLE ======================= */
.Lhlle:
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  SLv, %xmm0
        vcmpltsd %xmm0, %xmm15, %xmm1           /* 0 < SL  i.e. SL > 0 */
        vmovmskpd %xmm1, %eax
        test    $1, %eax
        jnz     .Lflux_left

        vmovsd  SRv, %xmm1
        vcmpltsd %xmm15, %xmm1, %xmm2           /* SR < 0 */
        vmovmskpd %xmm2, %eax
        test    $1, %eax
        jnz     .Lflux_right

        /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vmovsd  SLv, %xmm0                      /* SL */
        vmovsd  SRv, %xmm1                      /* SR */
        vmulsd  %xmm0, %xmm1, %xmm2             /* SR*SL */
        vsubsd  %xmm0, %xmm1, %xmm3             /* SR-SL */

        vmovsd  FL0, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  FR0, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmovsd  UR0, %xmm5
        vsubsd  UL0, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 0(%r14)

        vmovsd  FL1, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  FR1, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmovsd  UR1, %xmm5
        vsubsd  UL1, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r14)

        vmovsd  FL2, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  FR2, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmovsd  UR2, %xmm5
        vsubsd  UL2, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 16(%r14)

        vmovsd  FL3, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  FR3, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmovsd  UR3, %xmm5
        vsubsd  UL3, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 24(%r14)

        vmovsd  FL4, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  FR4, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmovsd  UR4, %xmm5
        vsubsd  UL4, %xmm5, %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, 32(%r14)
        jmp     .Lnext

/* ---------------- common tails ---------------- */
.Lflux_left:
        vmovsd  FL0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FL1, %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FL2, %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FL3, %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FL4, %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lnext

.Lflux_right:
        vmovsd  FR0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  FR1, %xmm0
        vmovsd  %xmm0, 8(%r14)
        vmovsd  FR2, %xmm0
        vmovsd  %xmm0, 16(%r14)
        vmovsd  FR3, %xmm0
        vmovsd  %xmm0, 24(%r14)
        vmovsd  FR4, %xmm0
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lnext

.Lzero_flux:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r14)
        vmovsd  %xmm0, 8(%r14)
        vmovsd  %xmm0, 16(%r14)
        vmovsd  %xmm0, 24(%r14)
        vmovsd  %xmm0, 32(%r14)

.Lnext:
        add     $56, %r12
        add     $56, %r13
        add     $8, %rbx
        add     $40, %r14
        dec     %r15
        jnz     .Lface_loop

        add     $320, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
