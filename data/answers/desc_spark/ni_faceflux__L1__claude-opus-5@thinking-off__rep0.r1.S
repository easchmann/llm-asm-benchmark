/* ni_faceflux - WENO5-Z reconstruction + HLL/HLLC Riemann solver
 *               + artificial viscosity.
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *   16(%rbp) = flux   (9th argument, passed on the stack)
 *
 * q      : 7 doubles per cell; cell i starts at q + 56*(i+3)
 * shock  : shock[i+1] belongs to cell i  -> shock + 8*(i+1)
 * flux   : 5 doubles per face; face f at flux + 40*f
 *
 * One pass over cells c = -1 .. n.  Each iteration computes flat[c] and the
 * WENO states left[c][0..6] / right[c][0..6].  Face f = c consumes
 * right[c-1] (kept in a 7-double buffer from the previous iteration) and
 * left[c], so no O(n) scratch storage is needed.
 *
 * NOTE: all frame slots start at -64(%rbp) and below, so that the five
 * callee-saved registers pushed after the frame pointer (living at
 * -8(%rbp) .. -40(%rbp)) are never touched by local stores.
 */

#define PREVR  -128         /* right[c-1], 7 doubles            */
#define CURL   -192         /* left[c],    7 doubles            */
#define CURR   -256         /* right[c],   7 doubles            */
#define V_TINY -264
#define V_SDEN -272
#define V_SPRE -280
#define V_CVIS -288
#define V_FLUX -296
#define V_FLAT -304
#define V_N    -312
#define V_Q    -320
#define V_SHK  -328
#define V_HYB  -336
#define V_C    -344
#define UL     -400         /* 5 doubles */
#define FL     -448         /* 5 doubles */
#define UR     -496         /* 5 doubles */
#define FR     -544         /* 5 doubles */
#define FF     -592         /* 5 doubles, resulting face flux */
#define T0     -600
#define T1     -608
#define T2     -616
#define T3     -624
#define T4     -632
#define T5     -640

    .text
    .p2align 4
    .globl ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $768, %rsp

    mov     %rdi, V_N(%rbp)
    mov     %rsi, V_Q(%rbp)
    mov     %rdx, V_SHK(%rbp)
    mov     %rcx, V_HYB(%rbp)
    mov     16(%rbp), %rax                  /* flux */
    mov     %rax, V_FLUX(%rbp)
    vmovsd  %xmm0, V_TINY(%rbp)
    vmovsd  %xmm1, V_SDEN(%rbp)
    vmovsd  %xmm2, V_SPRE(%rbp)
    vmovsd  %xmm3, V_CVIS(%rbp)

    movq    $-1, V_C(%rbp)                  /* c = -1 */

/* ====================================================================== */
.Lcell_loop:
    mov     V_C(%rbp), %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    add     V_Q(%rbp), %rax
    mov     %rax, %rbx                      /* rbx = &q[cell c][0] */

/* ---------------------- STEP 1: flattening ---------------------------- */
    vmovsd  88(%rbx), %xmm0                 /* p[c+1] = 32+56  */
    vsubsd  -24(%rbx), %xmm0, %xmm0         /* p[c-1] = 32-56  */
    vandpd  .LCabs(%rip), %xmm0, %xmm0      /* d1 */
    vmovsd  144(%rbx), %xmm1                /* p[c+2] = 32+112 */
    vsubsd  -80(%rbx), %xmm1, %xmm1         /* p[c-2] = 32-112 */
    vandpd  .LCabs(%rip), %xmm1, %xmm1      /* d2 */

    vmaxsd  .LC1em99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2             /* b = d1/max(d2,1e-99) */

    vmovsd  40(%rbx), %xmm3                 /* gamma[c] */
    vmulsd  32(%rbx), %xmm3, %xmm3          /* gamma*p   */
    vdivsd  %xmm3, %xmm0, %xmm3             /* z */

    vmovsd  .LC085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4             /* 0.85 - b */
    vdivsd  .LC010(%rip), %xmm4, %xmm4      /* / 0.10   */
    vminsd  .LCone(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4             /* a */

    vmovsd  .LCone(%rip), %xmm6             /* g = 1 */
    vmovsd  64(%rbx), %xmm7                 /* u[c+1] = 8+56 */
    vmovsd  8(%rbx), %xmm8                  /* u[c] */
    vcomisd %xmm7, %xmm8                    /* u[c] vs u[c+1] */
    jbe     .Lflat_done                     /* not (u[c+1] < u[c]) */
    vmovsd  .LC075(%rip), %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9             /* 0.75 - z */
    vdivsd  .LC050(%rip), %xmm9, %xmm9      /* / 0.50   */
    vminsd  .LCone(%rip), %xmm9, %xmm9
    vmaxsd  %xmm4, %xmm9, %xmm6             /* g = max(a, ...) */
.Lflat_done:
    vminsd  .LCone(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, V_FLAT(%rbp)             /* flat[c] */

/* ---------------------- STEP 2: WENO states --------------------------- */
    xor     %r12, %r12                      /* k = 0 */
.Lweno_loop:
    lea     (%rbx,%r12,8), %r13
    vmovsd  -112(%r13), %xmm0               /* s0 */
    vmovsd   -56(%r13), %xmm1               /* s1 */
    vmovsd      (%r13), %xmm2               /* s2 */
    vmovsd    56(%r13), %xmm3               /* s3 */
    vmovsd   112(%r13), %xmm4               /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    vaddsd  %xmm0, %xmm2, %xmm5
    vaddsd  %xmm1, %xmm1, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC13o12(%rip), %xmm5, %xmm5
    vmulsd  .LC3(%rip), %xmm2, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7
    vmulsd  .LC4(%rip), %xmm1, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LCqtr(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5             /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    vaddsd  %xmm1, %xmm3, %xmm6
    vaddsd  %xmm2, %xmm2, %xmm8
    vsubsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13o12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LCqtr(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6             /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    vaddsd  %xmm2, %xmm4, %xmm8
    vaddsd  %xmm3, %xmm3, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC13o12(%rip), %xmm8, %xmm8
    vmulsd  .LC3(%rip), %xmm2, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vmulsd  .LC4(%rip), %xmm3, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  .LCqtr(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8             /* b3 */

    /* tau = |b1 - b3| ; ck = 1 + tau/(bk + 1e-36) */
    vsubsd  %xmm8, %xmm5, %xmm9
    vandpd  .LCabs(%rip), %xmm9, %xmm9      /* tau */
    vmovsd  .LC1em36(%rip), %xmm10
    vmovsd  .LCone(%rip), %xmm7

    vaddsd  %xmm10, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm9, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11           /* c1 */
    vaddsd  %xmm10, %xmm6, %xmm12
    vdivsd  %xmm12, %xmm9, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12           /* c2 */
    vaddsd  %xmm10, %xmm8, %xmm13
    vdivsd  %xmm13, %xmm9, %xmm13
    vaddsd  %xmm7, %xmm13, %xmm13           /* c3 */

    vmovsd  .LC6(%rip), %xmm7               /* 6.0 */

    /* ---- right state ---- */
    /* R1 = (2s0 - 7s1 + 11s2)/6 */
    vmulsd  .LC2(%rip), %xmm0, %xmm14
    vmulsd  .LC7(%rip), %xmm1, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmulsd  .LC11(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T0(%rbp)
    /* R2 = (-s1 + 5s2 + 2s3)/6 */
    vmulsd  .LC5(%rip), %xmm2, %xmm14
    vsubsd  %xmm1, %xmm14, %xmm14
    vmulsd  .LC2(%rip), %xmm3, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T1(%rbp)
    /* R3 = (2s2 + 5s3 - s4)/6 */
    vmulsd  .LC2(%rip), %xmm2, %xmm14
    vmulsd  .LC5(%rip), %xmm3, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vsubsd  %xmm4, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T2(%rbp)

    vmulsd  .LC01(%rip), %xmm11, %xmm14     /* w1 */
    vmulsd  .LC06(%rip), %xmm12, %xmm15     /* w2 */
    vmulsd  .LC03(%rip), %xmm13, %xmm10     /* w3 */
    vaddsd  %xmm15, %xmm14, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9            /* sum */
    vmulsd  T0(%rbp), %xmm14, %xmm14
    vmulsd  T1(%rbp), %xmm15, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  T2(%rbp), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm14, %xmm14
    vdivsd  %xmm9, %xmm14, %xmm14           /* r */
    vmovsd  %xmm14, T3(%rbp)

    /* ---- left state ---- */
    /* L1 = (-s0 + 5s1 + 2s2)/6 */
    vmulsd  .LC5(%rip), %xmm1, %xmm14
    vsubsd  %xmm0, %xmm14, %xmm14
    vmulsd  .LC2(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T0(%rbp)
    /* L2 = (2s1 + 5s2 - s3)/6 */
    vmulsd  .LC2(%rip), %xmm1, %xmm14
    vmulsd  .LC5(%rip), %xmm2, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vsubsd  %xmm3, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T1(%rbp)
    /* L3 = (11s2 - 7s3 + 2s4)/6 */
    vmulsd  .LC11(%rip), %xmm2, %xmm14
    vmulsd  .LC7(%rip), %xmm3, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmulsd  .LC2(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vmovsd  %xmm14, T2(%rbp)

    vmulsd  .LC03(%rip), %xmm11, %xmm14
    vmulsd  .LC06(%rip), %xmm12, %xmm15
    vmulsd  .LC01(%rip), %xmm13, %xmm10
    vaddsd  %xmm15, %xmm14, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  T0(%rbp), %xmm14, %xmm14
    vmulsd  T1(%rbp), %xmm15, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  T2(%rbp), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm14, %xmm14
    vdivsd  %xmm9, %xmm14, %xmm5            /* l */
    vmovsd  T3(%rbp), %xmm6                 /* r */

    /* flattening blend */
    vmovsd  V_FLAT(%rbp), %xmm7
    vmovsd  .LCone(%rip), %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8             /* 1 - flat */
    vmulsd  %xmm2, %xmm8, %xmm8             /* (1-flat)*s2 */
    vmulsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm8, %xmm5, %xmm5             /* l */
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6             /* r */

    /* if (r-s2)*(s2-l) <= 0 -> l = r = s2 */
    vsubsd  %xmm2, %xmm6, %xmm9
    vsubsd  %xmm5, %xmm2, %xmm10
    vmulsd  %xmm10, %xmm9, %xmm9
    vxorpd  %xmm11, %xmm11, %xmm11
    vcomisd %xmm11, %xmm9
    ja      .Lmono_ok
    vmovapd %xmm2, %xmm5
    vmovapd %xmm2, %xmm6
.Lmono_ok:
    lea     CURL(%rbp), %rax
    vmovsd  %xmm5, (%rax,%r12,8)
    lea     CURR(%rbp), %rax
    vmovsd  %xmm6, (%rax,%r12,8)

    inc     %r12
    cmp     $7, %r12
    jl      .Lweno_loop

    /* clamp rho and p in both reconstructed states */
    vmovsd  V_SDEN(%rbp), %xmm0
    vmovsd  V_SPRE(%rbp), %xmm1
    vmovsd  CURL+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, CURL+0(%rbp)
    vmovsd  CURL+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, CURL+32(%rbp)
    vmovsd  CURR+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, CURR+0(%rbp)
    vmovsd  CURR+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, CURR+32(%rbp)

/* --------------- STEP 3/4: face f = c  (only when c >= 0) ------------- */
    mov     V_C(%rbp), %r14                 /* f = c */
    test    %r14, %r14
    js      .Lno_face

    /* vacuum gate: min(rhoL,rhoR,pL,pR) < tiny ? */
    vmovsd  PREVR+0(%rbp), %xmm0
    vminsd  CURL+0(%rbp), %xmm0, %xmm0
    vminsd  PREVR+32(%rbp), %xmm0, %xmm0
    vminsd  CURL+32(%rbp), %xmm0, %xmm0
    vmovsd  V_TINY(%rbp), %xmm1
    vcomisd %xmm0, %xmm1
    ja      .Lzero_flux

    /* ---- U_L / F_L from PREVR ---- */
    lea     PREVR(%rbp), %r15
    lea     UL(%rbp), %r13
    lea     FL(%rbp), %r12
    vmovsd  0(%r15), %xmm0                  /* rho */
    vmovsd  8(%r15), %xmm1                  /* u   */
    vmovsd  16(%r15), %xmm2                 /* v   */
    vmovsd  24(%r15), %xmm3                 /* w   */
    vmovsd  32(%r15), %xmm4                 /* p   */
    vmovsd  48(%r15), %xmm5                 /* re  */
    vmovsd  %xmm0, 0(%r13)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, 8(%r13)
    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  %xmm7, 16(%r13)
    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  %xmm8, 24(%r13)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%r13)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, 0(%r12)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r12)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r12)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%r12)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r12)

    /* ---- U_R / F_R from CURL ---- */
    lea     CURL(%rbp), %r15
    lea     UR(%rbp), %r13
    lea     FR(%rbp), %r12
    vmovsd  0(%r15), %xmm0
    vmovsd  8(%r15), %xmm1
    vmovsd  16(%r15), %xmm2
    vmovsd  24(%r15), %xmm3
    vmovsd  32(%r15), %xmm4
    vmovsd  48(%r15), %xmm5
    vmovsd  %xmm0, 0(%r13)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, 8(%r13)
    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  %xmm7, 16(%r13)
    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  %xmm8, 24(%r13)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%r13)
    vmulsd  %xmm1, %xmm0, %xmm10
    vmovsd  %xmm10, 0(%r12)
    vmulsd  %xmm1, %xmm6, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r12)
    vmulsd  %xmm1, %xmm7, %xmm10
    vmovsd  %xmm10, 16(%r12)
    vmulsd  %xmm1, %xmm8, %xmm10
    vmovsd  %xmm10, 24(%r12)
    vaddsd  %xmm4, %xmm9, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r12)

    /* ---- wave speeds SL, SR ---- */
    vmovsd  PREVR+40(%rbp), %xmm0
    vmulsd  PREVR+32(%rbp), %xmm0, %xmm0
    vdivsd  PREVR+0(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0             /* cL */
    vmovsd  CURL+40(%rbp), %xmm1
    vmulsd  CURL+32(%rbp), %xmm1, %xmm1
    vdivsd  CURL+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1             /* cR */
    vmovsd  PREVR+8(%rbp), %xmm2            /* uL */
    vmovsd  CURL+8(%rbp), %xmm3             /* uR */
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4             /* SL */
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6             /* SR */
    vmovsd  %xmm4, T4(%rbp)
    vmovsd  %xmm6, T5(%rbp)

    /* ---- pick solver ---- */
    mov     V_HYB(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc
    mov     V_SHK(%rbp), %rcx
    mov     (%rcx,%r14,8), %rax             /* shock of cell f-1 */
    or      8(%rcx,%r14,8), %rax            /* shock of cell f   */
    test    %rax, %rax
    jz      .Lhllc

/* ------------------------------ HLL ---------------------------------- */
    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm4                    /* SL vs 0 */
    ja      .Lcopy_FL                       /* SL > 0 */
    vcomisd %xmm8, %xmm6                    /* SR vs 0 */
    jb      .Lcopy_FR                       /* SR < 0 */
    vsubsd  %xmm4, %xmm6, %xmm9             /* SR - SL */
    vmulsd  %xmm4, %xmm6, %xmm10            /* SR * SL */
    xor     %r12, %r12
.Lhll_lp:
    lea     FL(%rbp), %rax
    vmovsd  (%rax,%r12,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    lea     FR(%rbp), %rax
    vmovsd  (%rax,%r12,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    lea     UR(%rbp), %rax
    vmovsd  (%rax,%r12,8), %xmm1
    lea     UL(%rbp), %rax
    vsubsd  (%rax,%r12,8), %xmm1, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0
    lea     FF(%rbp), %rax
    vmovsd  %xmm0, (%rax,%r12,8)
    inc     %r12
    cmp     $5, %r12
    jl      .Lhll_lp
    jmp     .Lvisc

.Lcopy_FL:
    xor     %r12, %r12
.Lcfl_lp:
    lea     FL(%rbp), %rax
    vmovsd  (%rax,%r12,8), %xmm0
    lea     FF(%rbp), %rax
    vmovsd  %xmm0, (%rax,%r12,8)
    inc     %r12
    cmp     $5, %r12
    jl      .Lcfl_lp
    jmp     .Lvisc

.Lcopy_FR:
    xor     %r12, %r12
.Lcfr_lp:
    lea     FR(%rbp), %rax
    vmovsd  (%rax,%r12,8), %xmm0
    lea     FF(%rbp), %rax
    vmovsd  %xmm0, (%rax,%r12,8)
    inc     %r12
    cmp     $5, %r12
    jl      .Lcfr_lp
    jmp     .Lvisc

/* ------------------------------ HLLC --------------------------------- */
.Lhllc:
    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm4                    /* SL vs 0 */
    jae     .Lcopy_FL                       /* SL >= 0 */
    vcomisd %xmm8, %xmm6                    /* SR vs 0 */
    jb      .Lcopy_FR                       /* SR < 0 */

    vmovsd  PREVR+8(%rbp), %xmm2            /* uL */
    vmovsd  CURL+8(%rbp), %xmm3             /* uR */
    vsubsd  %xmm2, %xmm4, %xmm0
    vmulsd  PREVR+0(%rbp), %xmm0, %xmm0     /* lm = rhoL*(SL-uL) */
    vsubsd  %xmm3, %xmm6, %xmm1
    vmulsd  CURL+0(%rbp), %xmm1, %xmm1      /* rm = rhoR*(SR-uR) */

    vmulsd  %xmm3, %xmm1, %xmm9             /* rm*uR */
    vmulsd  %xmm2, %xmm0, %xmm10            /* lm*uL */
    vsubsd  %xmm10, %xmm9, %xmm9
    vaddsd  PREVR+32(%rbp), %xmm9, %xmm9    /* + pL */
    vsubsd  CURL+32(%rbp), %xmm9, %xmm9     /* - pR */
    vsubsd  %xmm0, %xmm1, %xmm10            /* rm - lm */
    vdivsd  %xmm10, %xmm9, %xmm9            /* qs */

    vsubsd  %xmm2, %xmm9, %xmm11
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  PREVR+32(%rbp), %xmm11, %xmm11  /* ps */

    vmovsd  %xmm9, T2(%rbp)                 /* qs */
    vmovsd  %xmm11, T3(%rbp)                /* ps */

    vcomisd %xmm8, %xmm9                    /* qs vs 0 */
    jb      .Lhllc_right
    lea     PREVR(%rbp), %r15               /* state K = L */
    lea     UL(%rbp), %r13
    lea     FL(%rbp), %r12
    vmovapd %xmm4, %xmm12                   /* S = SL */
    jmp     .Lhllc_go
.Lhllc_right:
    lea     CURL(%rbp), %r15                /* state K = R */
    lea     UR(%rbp), %r13
    lea     FR(%rbp), %r12
    vmovapd %xmm6, %xmm12                   /* S = SR */
.Lhllc_go:
    vmovsd  8(%r15), %xmm0                  /* u_K */
    vsubsd  %xmm0, %xmm12, %xmm13           /* nk = S - u_K */
    vsubsd  %xmm9, %xmm12, %xmm14           /* dk = S - qs  */
    vdivsd  %xmm14, %xmm13, %xmm15          /* nk/dk */

    vmovsd  0(%r15), %xmm1                  /* rho_K */
    vmulsd  %xmm15, %xmm1, %xmm2            /* Us0 */
    vmulsd  %xmm9, %xmm2, %xmm3             /* Us1 = Us0*qs */
    vmovsd  16(%r13), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4            /* Us2 */
    vmovsd  24(%r13), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5            /* Us3 */
    vmovsd  32(%r13), %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6            /* U4*nk */
    vmovsd  T3(%rbp), %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7             /* ps*qs */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  32(%r15), %xmm7                 /* p_K */
    vmulsd  %xmm0, %xmm7, %xmm7             /* p_K*u_K */
    vsubsd  %xmm7, %xmm6, %xmm6
    vdivsd  %xmm14, %xmm6, %xmm6            /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    vsubsd  0(%r13), %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  0(%r12), %xmm2, %xmm2
    vmovsd  %xmm2, FF+0(%rbp)
    vsubsd  8(%r13), %xmm3, %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  8(%r12), %xmm3, %xmm3
    vmovsd  %xmm3, FF+8(%rbp)
    vsubsd  16(%r13), %xmm4, %xmm4
    vmulsd  %xmm12, %xmm4, %xmm4
    vaddsd  16(%r12), %xmm4, %xmm4
    vmovsd  %xmm4, FF+16(%rbp)
    vsubsd  24(%r13), %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  24(%r12), %xmm5, %xmm5
    vmovsd  %xmm5, FF+24(%rbp)
    vsubsd  32(%r13), %xmm6, %xmm6
    vmulsd  %xmm12, %xmm6, %xmm6
    vaddsd  32(%r12), %xmm6, %xmm6
    vmovsd  %xmm6, FF+32(%rbp)
    jmp     .Lvisc

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, FF+0(%rbp)
    vmovsd  %xmm0, FF+8(%rbp)
    vmovsd  %xmm0, FF+16(%rbp)
    vmovsd  %xmm0, FF+24(%rbp)
    vmovsd  %xmm0, FF+32(%rbp)

/* ------------------- STEP 4: artificial viscosity --------------------- */
.Lvisc:
    vmovsd  V_CVIS(%rbp), %xmm15
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm15
    je      .Lstore_flux                    /* cvisc == 0 -> skip */

    /* recompute cell pointers (rbx was clobbered by the WENO loop users) */
    mov     V_C(%rbp), %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    add     V_Q(%rbp), %rax
    mov     %rax, %r13                      /* B = cell f   */
    lea     -56(%rax), %r15                 /* A = cell f-1 */

    /* nu = cvisc * max(uA - uB, 0) */
    vmovsd  8(%r15), %xmm1
    vsubsd  8(%r13), %xmm1, %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm14           /* nu */

    /* C_A */
    vmovsd  0(%r15), %xmm0
    vmovsd  8(%r15), %xmm1
    vmovsd  16(%r15), %xmm2
    vmovsd  24(%r15), %xmm3
    vmovsd  48(%r15), %xmm5
    vmovsd  %xmm0, T0(%rbp)
    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  %xmm6, T1(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  %xmm7, T2(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  %xmm8, T3(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm11            /* C_A[4] */

    /* C_B and F += nu*(C_A - C_B) */
    vmovsd  0(%r13), %xmm0
    vmovsd  8(%r13), %xmm1
    vmovsd  16(%r13), %xmm2
    vmovsd  24(%r13), %xmm3
    vmovsd  48(%r13), %xmm5

    vmovsd  T0(%rbp), %xmm12
    vsubsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12
    vaddsd  FF+0(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, FF+0(%rbp)

    vmulsd  %xmm1, %xmm0, %xmm6
    vmovsd  T1(%rbp), %xmm12
    vsubsd  %xmm6, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12
    vaddsd  FF+8(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, FF+8(%rbp)

    vmulsd  %xmm2, %xmm0, %xmm7
    vmovsd  T2(%rbp), %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12
    vaddsd  FF+16(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, FF+16(%rbp)

    vmulsd  %xmm3, %xmm0, %xmm8
    vmovsd  T3(%rbp), %xmm12
    vsubsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12
    vaddsd  FF+24(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, FF+24(%rbp)

    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  .LChalf(%rip), %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9             /* C_B[4] */
    vsubsd  %xmm9, %xmm11, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12
    vaddsd  FF+32(%rbp), %xmm12, %xmm12
    vmovsd  %xmm12, FF+32(%rbp)

.Lstore_flux:
    mov     V_FLUX(%rbp), %rax
    imul    $40, %r14, %rcx
    add     %rcx, %rax
    vmovsd  FF+0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%rax)
    vmovsd  FF+8(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  FF+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  FF+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  FF+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lno_face:
    /* prevR <- curR  (7 doubles), scalar copies only */
    vmovsd  CURR+0(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+0(%rbp)
    vmovsd  CURR+8(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+8(%rbp)
    vmovsd  CURR+16(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+16(%rbp)
    vmovsd  CURR+24(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+24(%rbp)
    vmovsd  CURR+32(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+32(%rbp)
    vmovsd  CURR+40(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+40(%rbp)
    vmovsd  CURR+48(%rbp), %xmm0
    vmovsd  %xmm0, PREVR+48(%rbp)

    mov     V_C(%rbp), %rax
    inc     %rax
    mov     %rax, V_C(%rbp)
    cmp     V_N(%rbp), %rax
    jle     .Lcell_loop

    add     $768, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

/* ====================================================================== */
    .section .rodata
    .p2align 4
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .p2align 3
.LCone:     .double 1.0
.LChalf:    .double 0.5
.LCqtr:     .double 0.25
.LC2:       .double 2.0
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC5:       .double 5.0
.LC6:       .double 6.0
.LC7:       .double 7.0
.LC11:      .double 11.0
.LC13o12:   .double 1.0833333333333333333333333333
.LC01:      .double 0.1
.LC03:      .double 0.3
.LC06:      .double 0.6
.LC010:     .double 0.10
.LC050:     .double 0.50
.LC085:     .double 0.85
.LC075:     .double 0.75
.LC1em99:   .double 1e-99
.LC1em36:   .double 1e-36
