/* spark_riemann: HLLC / HLLE Riemann solver
 * x86-64 Linux, System V AMD64 ABI, GNU as (AT&T syntax)
 * SSE2 / AVX / AVX2 only (no AVX-512).
 *
 * void spark_riemann(long n,               %rdi
 *                    const double *qm,     %rsi
 *                    const double *qp,     %rdx
 *                    const long   *shock,  %rcx
 *                    long hybrid,          %r8
 *                    double tiny,          %xmm0
 *                    double *flux)         %r9
 *
 * Face f (0 <= f <= n):
 *   L = qp of cell f-1 -> qp[7*f  + v]
 *   R = qm of cell f   -> qm[7*(f+1) + v]
 *   shock(f-1) = shock[f], shock(f) = shock[f+1]
 *   flux[5*f + v]
 *
 * Scalar (one face at a time) implementation.  All arithmetic is scalar
 * double precision, performed in the same order as the reference formulas.
 *
 * NOTE on the frame: the callee-saved registers are pushed first, then a
 * local area is allocated and %rbp is pointed at the TOP of that local
 * area (i.e. below the saved registers).  All locals are addressed with
 * negative offsets from %rbp, so they can never clobber the saved
 * registers that live above.
 */

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

/* ------------------------------------------------------------------ */
/* Local frame layout (relative to %rbp, all 8-byte doubles/longs)     */
/*                                                                     */
/*  Left state:                                                        */
/*   -8   rho_L     -16  u_L      -24  v_L      -32  w_L               */
/*   -40  p_L       -48  gam_L    -56  re_L     -64  E_L               */
/*  Right state:                                                       */
/*   -72  rho_R     -80  u_R      -88  v_R      -96  w_R               */
/*   -104 p_R       -112 gam_R    -120 re_R     -128 E_R               */
/*  Wave speeds / scratch:                                             */
/*   -136 SL        -144 SR       -152 qs       -160 ps                */
/*   -168 c_L       -176 c_R                                           */
/*  U_L[5]: -184 -192 -200 -208 -216                                   */
/*  U_R[5]: -224 -232 -240 -248 -256                                   */
/*  F_L[5]: -264 -272 -280 -288 -296                                   */
/*  F_R[5]: -304 -312 -320 -328 -336                                   */
/*  saved args: -344 n, -352 qm, -360 qp, -368 shock, -376 hybrid,      */
/*              -384 flux, -392 tiny, -400 f                           */
/* ------------------------------------------------------------------ */

#define L_RHO   -8
#define L_U     -16
#define L_V     -24
#define L_W     -32
#define L_P     -40
#define L_G     -48
#define L_RE    -56
#define L_E     -64

#define R_RHO   -72
#define R_U     -80
#define R_V     -88
#define R_W     -96
#define R_P     -104
#define R_G     -112
#define R_RE    -120
#define R_E     -128

#define S_SL    -136
#define S_SR    -144
#define S_QS    -152
#define S_PS    -160
#define S_CL    -168
#define S_CR    -176

#define UL0     -184
#define UL1     -192
#define UL2     -200
#define UL3     -208
#define UL4     -216

#define UR0     -224
#define UR1     -232
#define UR2     -240
#define UR3     -248
#define UR4     -256

#define FL0     -264
#define FL1     -272
#define FL2     -280
#define FL3     -288
#define FL4     -296

#define FR0     -304
#define FR1     -312
#define FR2     -320
#define FR3     -328
#define FR4     -336

#define A_N     -344
#define A_QM    -352
#define A_QP    -360
#define A_SHK   -368
#define A_HYB   -376
#define A_FLX   -384
#define A_TINY  -392
#define A_F     -400

/* Size of the local area addressed via negative offsets from %rbp.
 * Must be >= 400; rounded up for alignment. */
#define FRAME   416

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes; entry rsp was 8 mod 16 -> rsp now 8 mod 16 */
    sub     $(FRAME + 8), %rsp          /* keep 16-byte alignment */
    lea     FRAME(%rsp), %rbp           /* %rbp = top of local area */

    /* save arguments */
    mov     %rdi, A_N(%rbp)
    mov     %rsi, A_QM(%rbp)
    mov     %rdx, A_QP(%rbp)
    mov     %rcx, A_SHK(%rbp)
    mov     %r8,  A_HYB(%rbp)
    mov     %r9,  A_FLX(%rbp)
    vmovsd  %xmm0, A_TINY(%rbp)

    xorq    %rax, %rax
    mov     %rax, A_F(%rbp)             /* f = 0 */

/* ================================================================== */
.Lface_loop:
    mov     A_F(%rbp), %r10             /* f */

    /* index7 = 7*f */
    lea     (%r10,%r10,2), %rax         /* 3f  */
    lea     (%rax,%rax,1), %rax         /* 6f  */
    add     %r10, %rax                  /* 7f  */

    mov     A_QP(%rbp), %rdx
    lea     (%rdx,%rax,8), %rbx         /* &qp[7f]  = left state  */
    mov     A_QM(%rbp), %rsi
    lea     56(%rsi,%rax,8), %r12       /* &qm[7f+7] = right state */

    /* -------- load and store left state -------- */
    vmovsd   0(%rbx), %xmm0
    vmovsd   8(%rbx), %xmm1
    vmovsd  16(%rbx), %xmm2
    vmovsd  24(%rbx), %xmm3
    vmovsd  32(%rbx), %xmm4
    vmovsd  40(%rbx), %xmm5
    vmovsd  48(%rbx), %xmm6
    vmovsd  %xmm0, L_RHO(%rbp)
    vmovsd  %xmm1, L_U(%rbp)
    vmovsd  %xmm2, L_V(%rbp)
    vmovsd  %xmm3, L_W(%rbp)
    vmovsd  %xmm4, L_P(%rbp)
    vmovsd  %xmm5, L_G(%rbp)
    vmovsd  %xmm6, L_RE(%rbp)

    /* -------- load and store right state -------- */
    vmovsd   0(%r12), %xmm7
    vmovsd   8(%r12), %xmm8
    vmovsd  16(%r12), %xmm9
    vmovsd  24(%r12), %xmm10
    vmovsd  32(%r12), %xmm11
    vmovsd  40(%r12), %xmm12
    vmovsd  48(%r12), %xmm13
    vmovsd  %xmm7,  R_RHO(%rbp)
    vmovsd  %xmm8,  R_U(%rbp)
    vmovsd  %xmm9,  R_V(%rbp)
    vmovsd  %xmm10, R_W(%rbp)
    vmovsd  %xmm11, R_P(%rbp)
    vmovsd  %xmm12, R_G(%rbp)
    vmovsd  %xmm13, R_RE(%rbp)

    /* ---------------- tiny test ----------------
     * if any of rho_L, rho_R, p_L, p_R is > 0 and < tiny -> zero flux
     * xmm0=rho_L xmm4=p_L xmm7=rho_R xmm11=p_R
     */
    vmovsd  A_TINY(%rbp), %xmm14
    vxorpd  %xmm15, %xmm15, %xmm15      /* 0.0 */

    /* rho_L */
    vcmpltsd %xmm14, %xmm0, %xmm1       /* rho_L < tiny */
    vcmpltsd %xmm0,  %xmm15, %xmm2      /* 0 < rho_L    */
    vandpd   %xmm2,  %xmm1, %xmm1
    /* p_L */
    vcmpltsd %xmm14, %xmm4, %xmm2
    vcmpltsd %xmm4,  %xmm15, %xmm3
    vandpd   %xmm3,  %xmm2, %xmm2
    vorpd    %xmm2,  %xmm1, %xmm1
    /* rho_R */
    vcmpltsd %xmm14, %xmm7, %xmm2
    vcmpltsd %xmm7,  %xmm15, %xmm3
    vandpd   %xmm3,  %xmm2, %xmm2
    vorpd    %xmm2,  %xmm1, %xmm1
    /* p_R */
    vcmpltsd %xmm14, %xmm11, %xmm2
    vcmpltsd %xmm11, %xmm15, %xmm3
    vandpd   %xmm3,  %xmm2, %xmm2
    vorpd    %xmm2,  %xmm1, %xmm1

    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jz      .Lno_tiny

    /* ---- zero flux for this face and continue ---- */
    mov     A_F(%rbp), %r10
    lea     (%r10,%r10,4), %rax         /* 5f */
    mov     A_FLX(%rbp), %r9
    lea     (%r9,%rax,8), %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0,  0(%rax)
    vmovsd  %xmm0,  8(%rax)
    vmovsd  %xmm0, 16(%rax)
    vmovsd  %xmm0, 24(%rax)
    vmovsd  %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lno_tiny:
    /* ---------------- sound speeds ----------------
     * c_K = sqrt(gamma_K * p_K / rho_K)
     */
    vmovsd  L_G(%rbp), %xmm0
    vmulsd  L_P(%rbp), %xmm0, %xmm0
    vdivsd  L_RHO(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, S_CL(%rbp)           /* c_L */

    vmovsd  R_G(%rbp), %xmm1
    vmulsd  R_P(%rbp), %xmm1, %xmm1
    vdivsd  R_RHO(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, S_CR(%rbp)           /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  L_U(%rbp), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2         /* u_L - c_L */
    vmovsd  R_U(%rbp), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3         /* u_R - c_R */
    vminsd  %xmm3, %xmm2, %xmm4
    vmovsd  %xmm4, S_SL(%rbp)

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  L_U(%rbp), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2         /* u_L + c_L */
    vmovsd  R_U(%rbp), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3         /* u_R + c_R */
    vmaxsd  %xmm3, %xmm2, %xmm5
    vmovsd  %xmm5, S_SR(%rbp)

    /* ---------------- E_L, U_L, F_L ---------------- */
    vmovsd  L_U(%rbp), %xmm1            /* u */
    vmovsd  L_V(%rbp), %xmm2            /* v */
    vmovsd  L_W(%rbp), %xmm3            /* w */
    vmulsd  %xmm1, %xmm1, %xmm6         /* u*u */
    vmulsd  %xmm2, %xmm2, %xmm7         /* v*v */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7         /* w*w */
    vaddsd  %xmm7, %xmm6, %xmm6         /* u^2+v^2+w^2 */
    vmovsd  .LC_half(%rip), %xmm7
    vmulsd  L_RHO(%rbp), %xmm7, %xmm7   /* 0.5*rho */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  L_RE(%rbp), %xmm7, %xmm7    /* E_L */
    vmovsd  %xmm7, L_E(%rbp)

    vmovsd  L_RHO(%rbp), %xmm0
    vmovsd  %xmm0, UL0(%rbp)            /* rho */
    vmulsd  %xmm1, %xmm0, %xmm4         /* rho*u */
    vmovsd  %xmm4, UL1(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm5         /* rho*v */
    vmovsd  %xmm5, UL2(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm6         /* rho*w */
    vmovsd  %xmm6, UL3(%rbp)
    vmovsd  %xmm7, UL4(%rbp)            /* E */

    /* F_L */
    vmovsd  %xmm4, FL0(%rbp)            /* rho*u */
    vmulsd  %xmm1, %xmm4, %xmm8         /* rho*u*u */
    vaddsd  L_P(%rbp), %xmm8, %xmm8
    vmovsd  %xmm8, FL1(%rbp)
    vmulsd  %xmm2, %xmm4, %xmm8         /* rho*u*v */
    vmovsd  %xmm8, FL2(%rbp)
    vmulsd  %xmm3, %xmm4, %xmm8         /* rho*u*w */
    vmovsd  %xmm8, FL3(%rbp)
    vaddsd  L_P(%rbp), %xmm7, %xmm8     /* E+p */
    vmulsd  %xmm1, %xmm8, %xmm8         /* (E+p)*u */
    vmovsd  %xmm8, FL4(%rbp)

    /* ---------------- E_R, U_R, F_R ---------------- */
    vmovsd  R_U(%rbp), %xmm1
    vmovsd  R_V(%rbp), %xmm2
    vmovsd  R_W(%rbp), %xmm3
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_half(%rip), %xmm7
    vmulsd  R_RHO(%rbp), %xmm7, %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  R_RE(%rbp), %xmm7, %xmm7    /* E_R */
    vmovsd  %xmm7, R_E(%rbp)

    vmovsd  R_RHO(%rbp), %xmm0
    vmovsd  %xmm0, UR0(%rbp)
    vmulsd  %xmm1, %xmm0, %xmm4         /* rho*u */
    vmovsd  %xmm4, UR1(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm5
    vmovsd  %xmm5, UR2(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm6
    vmovsd  %xmm6, UR3(%rbp)
    vmovsd  %xmm7, UR4(%rbp)

    vmovsd  %xmm4, FR0(%rbp)
    vmulsd  %xmm1, %xmm4, %xmm8
    vaddsd  R_P(%rbp), %xmm8, %xmm8
    vmovsd  %xmm8, FR1(%rbp)
    vmulsd  %xmm2, %xmm4, %xmm8
    vmovsd  %xmm8, FR2(%rbp)
    vmulsd  %xmm3, %xmm4, %xmm8
    vmovsd  %xmm8, FR3(%rbp)
    vaddsd  R_P(%rbp), %xmm7, %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vmovsd  %xmm8, FR4(%rbp)

    /* destination pointer for this face */
    mov     A_F(%rbp), %r10
    lea     (%r10,%r10,4), %rax         /* 5f */
    mov     A_FLX(%rbp), %r9
    lea     (%r9,%rax,8), %r13          /* &flux[5f] */

    /* ---------------- choose scheme ---------------- */
    mov     A_HYB(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc

    mov     A_SHK(%rbp), %rcx
    mov     A_F(%rbp), %r10
    mov     (%rcx,%r10,8), %rax         /* shock[f]   = cell f-1 */
    test    %rax, %rax
    jnz     .Lhlle
    mov     8(%rcx,%r10,8), %rax        /* shock[f+1] = cell f   */
    test    %rax, %rax
    jnz     .Lhlle
    jmp     .Lhllc

/* ====================== HLLE ====================== */
.Lhlle:
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  S_SL(%rbp), %xmm0
    vcmpltsd %xmm0, %xmm15, %xmm1       /* 0 < SL  i.e. SL > 0 */
    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jnz     .Lcopy_FL

    vmovsd  S_SR(%rbp), %xmm0
    vcmpltsd %xmm15, %xmm0, %xmm1       /* SR < 0 */
    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jnz     .Lcopy_FR

    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    vmovsd  S_SR(%rbp), %xmm10          /* SR */
    vmovsd  S_SL(%rbp), %xmm11          /* SL */
    vmulsd  %xmm11, %xmm10, %xmm12      /* SR*SL */
    vsubsd  %xmm11, %xmm10, %xmm13      /* SR-SL */

    /* component 0 */
    vmovsd  FL0(%rbp), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  FR0(%rbp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR0(%rbp), %xmm2
    vsubsd  UL0(%rbp), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r13)

    /* component 1 */
    vmovsd  FL1(%rbp), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  FR1(%rbp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR1(%rbp), %xmm2
    vsubsd  UL1(%rbp), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r13)

    /* component 2 */
    vmovsd  FL2(%rbp), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  FR2(%rbp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR2(%rbp), %xmm2
    vsubsd  UL2(%rbp), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r13)

    /* component 3 */
    vmovsd  FL3(%rbp), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  FR3(%rbp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR3(%rbp), %xmm2
    vsubsd  UL3(%rbp), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r13)

    /* component 4 */
    vmovsd  FL4(%rbp), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  FR4(%rbp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR4(%rbp), %xmm2
    vsubsd  UL4(%rbp), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r13)

    jmp     .Lnext_face

/* ====================== HLLC ====================== */
.Lhllc:
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  S_SL(%rbp), %xmm0
    vcmplesd %xmm0, %xmm15, %xmm1       /* 0 <= SL  i.e. SL >= 0 */
    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jnz     .Lcopy_FL

    /* qs numerator:
     *   rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
     * denominator:
     *   rho_R*(SR - u_R) - rho_L*(SL - u_L)
     */
    vmovsd  S_SR(%rbp), %xmm10
    vsubsd  R_U(%rbp), %xmm10, %xmm10   /* SR - u_R */
    vmovsd  S_SL(%rbp), %xmm11
    vsubsd  L_U(%rbp), %xmm11, %xmm11   /* SL - u_L */

    vmovsd  R_RHO(%rbp), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2        /* rho_R*(SR-u_R) */
    vmovsd  L_RHO(%rbp), %xmm3
    vmulsd  %xmm11, %xmm3, %xmm3        /* rho_L*(SL-u_L) */

    vmovsd  %xmm2, %xmm2, %xmm4
    vmulsd  R_U(%rbp), %xmm4, %xmm4     /* rho_R*(SR-u_R)*u_R */
    vmovsd  %xmm3, %xmm3, %xmm5
    vmulsd  L_U(%rbp), %xmm5, %xmm5     /* rho_L*(SL-u_L)*u_L */
    vsubsd  %xmm5, %xmm4, %xmm4
    vaddsd  L_P(%rbp), %xmm4, %xmm4
    vsubsd  R_P(%rbp), %xmm4, %xmm4     /* numerator */

    vsubsd  %xmm3, %xmm2, %xmm6         /* denominator */
    vdivsd  %xmm6, %xmm4, %xmm7         /* qs */
    vmovsd  %xmm7, S_QS(%rbp)

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L  = xmm3*(qs-u_L)+p_L */
    vmovsd  %xmm7, %xmm7, %xmm8
    vsubsd  L_U(%rbp), %xmm8, %xmm8     /* qs - u_L */
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  L_P(%rbp), %xmm8, %xmm8     /* ps */
    vmovsd  %xmm8, S_PS(%rbp)

    /* select side */
    vxorpd  %xmm15, %xmm15, %xmm15
    vcmplesd %xmm7, %xmm15, %xmm1       /* 0 <= qs */
    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jnz     .Lhllc_left

    vmovsd  S_SR(%rbp), %xmm0
    vcmplesd %xmm0, %xmm15, %xmm1       /* 0 <= SR */
    vmovmskpd %xmm1, %eax
    test    $1, %eax
    jnz     .Lhllc_right

    jmp     .Lcopy_FR

.Lhllc_left:
    /* K = L, S = SL : set up pointers in registers */
    lea     L_RHO(%rbp), %r14           /* base of chosen state block */
    lea     UL0(%rbp),   %r15           /* U_K */
    lea     FL0(%rbp),   %r11           /* F_K */
    vmovsd  S_SL(%rbp), %xmm9            /* S */
    jmp     .Lhllc_star

.Lhllc_right:
    lea     R_RHO(%rbp), %r14
    lea     UR0(%rbp),   %r15
    lea     FR0(%rbp),   %r11
    vmovsd  S_SR(%rbp), %xmm9

.Lhllc_star:
    /* state block layout from %r14 (offsets, since L_RHO..L_E descend by 8):
     *   0(%r14)   = rho_K
     *  -8(%r14)   = u_K
     * -16(%r14)   = v_K
     * -24(%r14)   = w_K
     * -32(%r14)   = p_K
     * -40(%r14)   = gam_K
     * -48(%r14)   = re_K
     * -56(%r14)   = E_K
     * U_K / F_K blocks: 0(%rX), -8, -16, -24, -32
     */
    vmovsd  S_QS(%rbp), %xmm7           /* qs */
    vmovsd  %xmm9, %xmm9, %xmm10        /* S  */

    /* d = S - qs */
    vsubsd  %xmm7, %xmm10, %xmm11       /* d */

    /* t = rho_K*(S - u_K)/d */
    vmovsd  %xmm10, %xmm10, %xmm12
    vsubsd  -8(%r14), %xmm12, %xmm12    /* S - u_K */
    vmulsd  0(%r14),  %xmm12, %xmm13    /* rho_K*(S-u_K) */
    vdivsd  %xmm11,   %xmm13, %xmm13    /* t */

    /* Us0 = t */
    vmovsd  %xmm13, %xmm13, %xmm0
    /* F0 = F_K0 + S*(Us0 - U_K0) */
    vsubsd  0(%r15), %xmm0, %xmm1
    vmulsd  %xmm10,  %xmm1, %xmm1
    vaddsd  0(%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 0(%r13)

    /* Us1 = t*qs */
    vmovsd  %xmm13, %xmm13, %xmm0
    vmulsd  %xmm7,  %xmm0, %xmm0
    vsubsd  -8(%r15), %xmm0, %xmm1
    vmulsd  %xmm10,   %xmm1, %xmm1
    vaddsd  -8(%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r13)

    /* Us2 = rho_K*v_K*(S-u_K)/d = t*v_K */
    vmovsd  %xmm13, %xmm13, %xmm0
    vmulsd  -16(%r14), %xmm0, %xmm0
    vsubsd  -16(%r15), %xmm0, %xmm1
    vmulsd  %xmm10,    %xmm1, %xmm1
    vaddsd  -16(%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 16(%r13)

    /* Us3 = t*w_K */
    vmovsd  %xmm13, %xmm13, %xmm0
    vmulsd  -24(%r14), %xmm0, %xmm0
    vsubsd  -24(%r15), %xmm0, %xmm1
    vmulsd  %xmm10,    %xmm1, %xmm1
    vaddsd  -24(%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 24(%r13)

    /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    vmovsd  -56(%r14), %xmm0            /* E_K */
    vmulsd  %xmm12, %xmm0, %xmm0        /* E_K*(S-u_K) */
    vdivsd  %xmm11, %xmm0, %xmm0
    vmovsd  S_PS(%rbp), %xmm2
    vmulsd  %xmm7,  %xmm2, %xmm2        /* ps*qs */
    vmovsd  -32(%r14), %xmm3            /* p_K */
    vmulsd  -8(%r14),  %xmm3, %xmm3     /* p_K*u_K */
    vsubsd  %xmm3,  %xmm2, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2,  %xmm0, %xmm0        /* Us4 */
    vsubsd  -32(%r15), %xmm0, %xmm1
    vmulsd  %xmm10,    %xmm1, %xmm1
    vaddsd  -32(%r11), %xmm1, %xmm1
    vmovsd  %xmm1, 32(%r13)

    jmp     .Lnext_face

/* ---------------- F = F_L ---------------- */
.Lcopy_FL:
    vmovsd  FL0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%r13)
    vmovsd  FL1(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r13)
    vmovsd  FL2(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r13)
    vmovsd  FL3(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r13)
    vmovsd  FL4(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r13)
    jmp     .Lnext_face

/* ---------------- F = F_R ---------------- */
.Lcopy_FR:
    vmovsd  FR0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%r13)
    vmovsd  FR1(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r13)
    vmovsd  FR2(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r13)
    vmovsd  FR3(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r13)
    vmovsd  FR4(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r13)
    /* fallthrough */

.Lnext_face:
    mov     A_F(%rbp), %rax
    inc     %rax
    mov     %rax, A_F(%rbp)
    cmp     A_N(%rbp), %rax
    jle     .Lface_loop

    add     $(FRAME + 8), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
