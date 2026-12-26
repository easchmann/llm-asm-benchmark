/* =====================================================================
 *  ni_faceflux
 *
 *    void ni_faceflux(long n, const double *q, const long *shock,
 *                     long hybrid, double tiny, double smalldens,
 *                     double smallpres, double cvisc, double *flux);
 *
 *  x86-64, Linux, System V ABI, GNU assembler (AT&T syntax), SSE2 only.
 *  No external calls, no AVX-512, all sizes are runtime arguments.
 *
 *  q    : (n+6) cells, 7 doubles each  (cells -3 .. n+2)
 *         v = 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eps
 *         value of variable v of cell i is q[7*(i+3)+v]
 *  shock: (n+2) longs, shock[i+1] belongs to cell i (-1 <= i <= n)
 *  flux : 5*(n+1) doubles, face f (between cells f-1 and f)
 * ===================================================================== */

    .text
    .p2align 4
    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $640, %rsp

    /* ---------------- stack layout ------------------------------
       0     L[7]    rebuilt state of cell f-1  (V_L)
       56    R[7]    rebuilt state of cell f    (V_R)
       112   S[7]    scratch for unused reconstructed half state
       176   hybrid
       184   tiny
       192   smalldens
       200   smallpres
       208   cvisc
       224   f_C
       232   1 - f_C
       240   S_L
       248   S_R
       256   q*
       264   p*
       320   U_L[5]      360  U_R[5]
       400   F_L[5]      440  F_R[5]
       480   U*_L[5]     520  U*_R[5]
       --------------------------------------------------------- */

    /* -------------- save the parameters ------------------------ */
    movq    %rdi, %r13                  /* n                              */
    movq    %rcx, 176(%rsp)             /* hybrid                         */
    movsd   %xmm0, 184(%rsp)            /* tiny                           */
    movsd   %xmm1, 192(%rsp)            /* smalldens                      */
    movsd   %xmm2, 200(%rsp)            /* smallpres                      */
    movsd   %xmm3, 208(%rsp)            /* cvisc                          */

    /* -------------- face loop initialise ----------------------- */
    movq    %rsi, %r12
    addq    $112, %r12          /* q[0] of cell A = f-1 = -1 when f = 0   */
    movq    %rdx, %r14          /* &shock[f]  (entry of cell A = f-1)     */
    movq    %r8,  %r15          /* &flux[5*f]                             */
    xorq    %rbx, %rbx          /* f = 0                                  */

    .p2align 4
.Lface_loop:
    cmpq    %r13, %rbx
    jg      .Lface_done

    /* ==========================================================
       side loop : s = 0 -> cell A (f-1), s = 1 -> cell B (f)
       q+ of cell A goes to L[], q- of cell B goes to R[],
       the two remaining half states go into the scratch S[].
       ========================================================== */
    movq    %r12, %rax
    xorl    %ecx, %ecx                  /* s = 0                          */

    .p2align 4
.Lside_loop:
    /* outp = rsp + 112*s (L or S) , outm = rsp + 112 - 56*s (S or R) */
    imulq   $112, %rcx, %r10
    addq    %rsp, %r10                  /* outp                           */
    imulq   $56, %rcx, %rdx
    leaq    112(%rsp), %r11
    subq    %rdx, %r11                  /* outm                           */

    /* ---------------- flattening factor f_C ------------------- */
    movsd   -24(%rax), %xmm0            /* p_{C-1}                        */
    movsd   88(%rax),  %xmm1            /* p_{C+1}                        */
    subsd   %xmm0, %xmm1                /* p_{C+1} - p_{C-1}              */
    movsd   -80(%rax), %xmm2            /* p_{C-2}                        */
    movsd   144(%rax), %xmm3            /* p_{C+2}                        */
    subsd   %xmm2, %xmm3                /* p_{C+2} - p_{C-2}              */
    movups  .Labs(%rip), %xmm10
    andpd   %xmm10, %xmm1               /* dp                             */
    andpd   %xmm10, %xmm3               /* d4                             */
    movsd   .Lc1e99(%rip), %xmm4
    maxsd   %xmm3, %xmm4                /* max(1e-99, d4)                 */
    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                /* b                              */
    movsd   40(%rax),  %xmm6            /* gamma_C                        */
    mulsd   32(%rax),  %xmm6            /* gamma_C * p_C                  */
    movapd  %xmm1, %xmm7
    divsd   %xmm6, %xmm7                /* Z                              */

    /* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
    movsd   .Lc0p85(%rip), %xmm8
    subsd   %xmm5, %xmm8
    divsd   .Lc0p1(%rip), %xmm8
    movsd   .LcOne(%rip), %xmm9
    minsd   %xmm8, %xmm9
    xorpd   %xmm11, %xmm11
    maxsd   %xmm9, %xmm11               /* a                              */

    /* e = min(1, (0.75 - Z)/(0.75 - 0.25))  (clamped to [0,1] below) */
    movsd   .Lc0p75(%rip), %xmm12
    subsd   %xmm7, %xmm12
    mulsd   .LcTwo(%rip), %xmm12        /* /(0.5) == *2                   */
    movsd   .LcOne(%rip), %xmm13
    minsd   %xmm12, %xmm13
    xorpd   %xmm14, %xmm14
    maxsd   %xmm13, %xmm14              /* e                              */
    maxsd   %xmm11, %xmm14              /* max(a, e)                      */

    /* f = (u_{C+1} < u_C) ? max(a,e) : 1 */
    movsd   .LcOne(%rip), %xmm15
    movsd   64(%rax), %xmm8             /* u_{C+1}                        */
    ucomisd 8(%rax), %xmm8              /* u_{C+1} ? u_C                  */
    jp      .Lf_one                     /* unordered  -> 1                */
    jae     .Lf_one                     /* u_{C+1} >= u_C -> 1            */
    movapd  %xmm14, %xmm15
.Lf_one:
    movsd   %xmm15, 224(%rsp)           /* f_C                            */
    movsd   .LcOne(%rip), %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm9, 232(%rsp)            /* 1 - f_C                        */

    /* ---------------- WENO 5 reconstruction ------------------- */
    leaq    -112(%rax), %r8             /* &q_{C-2}[0]                    */
    movl    $7, %r9d                    /* 7 variables                    */

    .p2align 4
.Lvar_loop:
    movsd   (%r8),      %xmm0           /* q_{-2}                         */
    movsd   56(%r8),    %xmm1           /* q_{-1}                         */
    movsd   112(%r8),   %xmm2           /* q_0                            */
    movsd   168(%r8),   %xmm3           /* q_{+1}                         */
    movsd   224(%r8),   %xmm4           /* q_{+2}                         */

    /* P1 = (1/3)q-2 - (7/6)q-1 + (11/6)q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lc1_3(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5                /* P1                             */

    /* P2 = -(1/6)q-1 + (5/6)q0 + (1/3)q1 */
    movsd   %xmm1, %xmm6
    mulsd   .Lcn1_6(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc1_3(%rip), %xmm7
    addsd   %xmm7, %xmm6                /* P2                             */

    /* P3 = (1/3)q0 + (5/6)q1 - (1/6)q2 */
    movsd   %xmm2, %xmm7
    mulsd   .Lc1_3(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lc5_6(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   .Lcn1_6(%rip), %xmm8
    addsd   %xmm8, %xmm7                /* P3                             */

    /* M1 = -(1/6)q-2 + (5/6)q-1 + (1/3)q0 */
    movsd   %xmm0, %xmm8
    mulsd   .Lcn1_6(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc5_6(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lc1_3(%rip), %xmm9
    addsd   %xmm9, %xmm8                /* M1                             */

    /* M2 = (1/3)q-1 + (5/6)q0 - (1/6)q1 */
    movsd   %xmm1, %xmm9
    mulsd   .Lc1_3(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lc5_6(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lcn1_6(%rip), %xmm10
    addsd   %xmm10, %xmm9               /* M2                             */

    /* M3 = (11/6)q0 - (7/6)q1 + (1/3)q2 */
    movsd   %xmm2, %xmm10
    mulsd   .Lc11_6(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lcn7_6(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lc1_3(%rip), %xmm11
    addsd   %xmm11, %xmm10              /* M3                             */

    /* beta1 = 13/12 (q-2-2q-1+q0)^2 + 1/4 (q-2-4q-1+3q0)^2 */
    movapd  %xmm0, %xmm11
    subsd   %xmm1, %xmm11
    subsd   %xmm1, %xmm11
    addsd   %xmm2, %xmm11               /* e1                             */
    movapd  %xmm2, %xmm12
    subsd   %xmm1, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm11, %xmm12              /* g1 = q-2 - 4 q-1 + 3 q0        */
    movapd  %xmm11, %xmm13
    mulsd   %xmm11, %xmm13
    mulsd   .Lc13_12(%rip), %xmm13
    movapd  %xmm12, %xmm14
    mulsd   %xmm12, %xmm14
    mulsd   .Lc025(%rip), %xmm14
    addsd   %xmm14, %xmm13              /* beta1                          */

    /* beta2 = 13/12 (q-1-2q0+q1)^2 + 1/4 (q-1-q1)^2 */
    movapd  %xmm1, %xmm11
    subsd   %xmm2, %xmm11
    subsd   %xmm2, %xmm11
    addsd   %xmm3, %xmm11               /* e2                             */
    movapd  %xmm1, %xmm12
    subsd   %xmm3, %xmm12               /* g2                             */
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    mulsd   .Lc13_12(%rip), %xmm14
    mulsd   %xmm12, %xmm12
    mulsd   .Lc025(%rip), %xmm12
    addsd   %xmm12, %xmm14
    movapd  %xmm14, %xmm11              /* beta2                          */

    /* beta3 = 13/12 (q0-2q1+q2)^2 + 1/4 (3q0-4q1+q2)^2 */
    movapd  %xmm2, %xmm12
    subsd   %xmm3, %xmm12
    subsd   %xmm3, %xmm12
    addsd   %xmm4, %xmm12               /* e3                             */
    movapd  %xmm2, %xmm14
    subsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm12, %xmm14              /* g3 = 3q0 - 4q1 + q2            */
    mulsd   %xmm12, %xmm12
    mulsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm14, %xmm14
    mulsd   .Lc025(%rip), %xmm14
    addsd   %xmm14, %xmm12              /* beta3                          */

    /* tau5 = |beta1 - beta3| */
    movapd  %xmm13, %xmm14
    subsd   %xmm12, %xmm14
    movups  .Labs(%rip), %xmm15
    andpd   %xmm15, %xmm14              /* tau5                           */

    /* t_k = 1 + tau5/(beta_k + 1e-36) */
    movapd  %xmm13, %xmm15
    addsd   .Lc1e36(%rip), %xmm15
    movapd  %xmm14, %xmm0
    divsd   %xmm15, %xmm0
    addsd   .LcOne(%rip), %xmm0         /* t1                             */
    movapd  %xmm11, %xmm15
    addsd   .Lc1e36(%rip), %xmm15
    movapd  %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    addsd   .LcOne(%rip), %xmm1         /* t2                             */
    movapd  %xmm12, %xmm15
    addsd   .Lc1e36(%rip), %xmm15
    movapd  %xmm14, %xmm3
    divsd   %xmm15, %xmm3
    addsd   .LcOne(%rip), %xmm3         /* t3                             */

    /* A+ = 0.1 t1 P1 + 0.6 t2 P2 + 0.3 t3 P3 */
    movapd  %xmm0, %xmm11
    mulsd   %xmm5, %xmm11
    mulsd   .Lc0p1(%rip), %xmm11
    movapd  %xmm1, %xmm12
    mulsd   %xmm6, %xmm12
    mulsd   .Lc0p6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   .Lc0p3(%rip), %xmm12
    addsd   %xmm12, %xmm11              /* A+                             */
    /* B+ = 0.1 t1 + 0.6 t2 + 0.3 t3 */
    movapd  %xmm0, %xmm12
    mulsd   .Lc0p1(%rip), %xmm12
    movapd  %xmm1, %xmm15
    mulsd   .Lc0p6(%rip), %xmm15
    addsd   %xmm15, %xmm12
    movapd  %xmm3, %xmm15
    mulsd   .Lc0p3(%rip), %xmm15
    addsd   %xmm15, %xmm12              /* B+                             */
    /* q+ = f_C * (A+/B+) + (1-f_C) q0 */
    movapd  %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    mulsd   224(%rsp), %xmm13
    movapd  %xmm2, %xmm15
    mulsd   232(%rsp), %xmm15
    addsd   %xmm15, %xmm13              /* q+                             */

    /* A- = 0.3 t1 M1 + 0.6 t2 M2 + 0.1 t3 M3 */
    movapd  %xmm0, %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   .Lc0p3(%rip), %xmm11
    movapd  %xmm1, %xmm12
    mulsd   %xmm9, %xmm12
    mulsd   .Lc0p6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   .Lc0p1(%rip), %xmm12
    addsd   %xmm12, %xmm11              /* A-                             */
    /* B- = 0.3 t1 + 0.6 t2 + 0.1 t3 */
    movapd  %xmm0, %xmm12
    mulsd   .Lc0p3(%rip), %xmm12
    movapd  %xmm1, %xmm15
    mulsd   .Lc0p6(%rip), %xmm15
    addsd   %xmm15, %xmm12
    movapd  %xmm3, %xmm15
    mulsd   .Lc0p1(%rip), %xmm15
    addsd   %xmm15, %xmm12              /* B-                             */
    /* q- = f_C * (A-/B-) + (1-f_C) q0 */
    movapd  %xmm11, %xmm14
    divsd   %xmm12, %xmm14
    mulsd   224(%rsp), %xmm14
    movapd  %xmm2, %xmm15
    mulsd   232(%rsp), %xmm15
    addsd   %xmm15, %xmm14              /* q-                             */

    /* if (q+ - q0)(q0 - q-) <= 0  -> both = q0 */
    movapd  %xmm13, %xmm15
    subsd   %xmm2, %xmm15
    movapd  %xmm2, %xmm12
    subsd   %xmm14, %xmm12
    mulsd   %xmm12, %xmm15
    xorpd   %xmm12, %xmm12
    ucomisd %xmm12, %xmm15
    jp      .Lclamp_keep
    ja      .Lclamp_keep
    movapd  %xmm2, %xmm13
    movapd  %xmm2, %xmm14
.Lclamp_keep:
    movsd   %xmm13, (%r10)              /* q+ output                      */
    movsd   %xmm14, (%r11)              /* q- output                      */

    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %r11
    decl    %r9d
    jnz     .Lvar_loop

    /* ---- next side ------------------------------------------- */
    addq    $56, %rax
    incq    %rcx
    cmpq    $2, %rcx
    jl      .Lside_loop

    /* ==========================================================
       Riemann solution, face f,  A = cell f-1 (L), B = cell f (R)
       ========================================================== */

    /* rho, p limited from below */
    movsd   192(%rsp), %xmm0            /* smalldens                      */
    maxsd   (%rsp),     %xmm0
    movsd   %xmm0, (%rsp)               /* rho_L                          */
    movsd   200(%rsp), %xmm1            /* smallpres                      */
    maxsd   32(%rsp),   %xmm1
    movsd   %xmm1, 32(%rsp)             /* p_L                            */
    movsd   192(%rsp), %xmm2
    maxsd   56(%rsp),   %xmm2
    movsd   %xmm2, 56(%rsp)             /* rho_R                          */
    movsd   200(%rsp), %xmm3
    maxsd   88(%rsp),   %xmm3
    movsd   %xmm3, 88(%rsp)             /* p_R                            */

    /* degenerate state test : 0 < x < tiny */
    movsd   184(%rsp), %xmm4            /* tiny                           */
    ucomisd %xmm4, %xmm0
    jb      .Lzero_flux
    ucomisd %xmm4, %xmm1
    jb      .Lzero_flux
    ucomisd %xmm4, %xmm2
    jb      .Lzero_flux
    ucomisd %xmm4, %xmm3
    jb      .Lzero_flux

    /* ---- S_L, S_R -------------------------------------------- */
    movsd   40(%rsp), %xmm5
    mulsd   32(%rsp), %xmm5
    divsd   (%rsp),  %xmm5
    sqrtsd  %xmm5, %xmm5                /* c_L                            */
    movsd   96(%rsp), %xmm6
    mulsd   88(%rsp), %xmm6
    divsd   56(%rsp), %xmm6
    sqrtsd  %xmm6, %xmm6                /* c_R                            */
    movsd   8(%rsp),  %xmm7             /* u_L                            */
    movsd   64(%rsp), %xmm8             /* u_R                            */
    movapd  %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm6, %xmm10
    movsd   %xmm9, %xmm11
    minsd   %xmm10, %xmm11              /* S_L                            */
    movapd  %xmm7, %xmm9
    addsd   %xmm5, %xmm9
    movapd  %xmm8, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm9, %xmm12
    maxsd   %xmm10, %xmm12              /* S_R                            */
    movsd   %xmm11, 240(%rsp)           /* S_L                            */
    movsd   %xmm12, 248(%rsp)           /* S_R                            */

    /* ---- U_s and F_s for both sides -------------------------- */
    leaq    (%rsp), %rsi
    leaq    320(%rsp), %rdi
    leaq    400(%rsp), %rdx
    movl    $2, %ecx

    .p2align 4
.Luf_loop:
    movsd   (%rsi),   %xmm0             /* rho                            */
    movsd   8(%rsi),  %xmm1             /* u                              */
    movsd   16(%rsi), %xmm2             /* v                              */
    movsd   24(%rsi), %xmm3             /* w                              */
    movsd   32(%rsi), %xmm4             /* p                              */
    movsd   48(%rsi), %xmm5             /* eps                            */

    /* E = 0.5 rho |u|^2 + eps */
    movapd  %xmm1, %xmm6
    mulsd   %xmm6, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm0, %xmm6
    mulsd   .Lc05(%rip), %xmm6
    addsd   %xmm5, %xmm6                /* E                              */

    /* U = (rho, rho u, rho v, rho w, E) */
    movsd   %xmm0, (%rdi)
    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 8(%rdi)
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%rdi)
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%rdi)
    movsd   %xmm6, 32(%rdi)

    /* F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u) */
    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, (%rdx)               /* rho u                          */
    movapd  %xmm7, %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, 8(%rdx)              /* rho u u + p                    */
    movapd  %xmm7, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, 16(%rdx)             /* rho u v                        */
    movapd  %xmm7, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, 24(%rdx)             /* rho u w                        */
    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 32(%rdx)             /* (E+p) u                        */

    addq    $56, %rsi
    addq    $40, %rdi
    addq    $40, %rdx
    decl    %ecx
    jnz     .Luf_loop

    /* ---- q* -------------------------------------------------- */
    movsd   240(%rsp), %xmm0            /* S_L                            */
    subsd   8(%rsp),  %xmm0             /* N_L = S_L - u_L                */
    movsd   248(%rsp), %xmm1            /* S_R                            */
    subsd   64(%rsp), %xmm1             /* N_R = S_R - u_R                */

    /* numerator */
    movsd   56(%rsp), %xmm2             /* rho_R                          */
    mulsd   64(%rsp), %xmm2             /* rho_R u_R                      */
    mulsd   %xmm1, %xmm2                /* rho_R u_R (S_R-u_R)            */
    movsd   (%rsp),   %xmm3             /* rho_L                          */
    mulsd   8(%rsp),  %xmm3             /* rho_L u_L                      */
    mulsd   %xmm0, %xmm3                /* rho_L u_L (S_L-u_L)            */
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4                /* rho_R u_R N_R - rho_L u_L N_L  */
    addsd   32(%rsp), %xmm4             /* + p_L                          */
    subsd   88(%rsp), %xmm4             /* - p_R                          */

    /* denominator */
    movsd   56(%rsp), %xmm2
    mulsd   %xmm1, %xmm2                /* rho_R N_R                      */
    movsd   (%rsp),   %xmm3
    mulsd   %xmm0, %xmm3                /* rho_L N_L                      */
    subsd   %xmm3, %xmm2                /* denominator                    */

    movapd  %xmm4, %xmm3
    divsd   %xmm2, %xmm3                /* q*                             */
    movsd   %xmm3, 256(%rsp)

    /* ---- p* = rho_L N_L (q* - u_L) + p_L --------------------- */
    movsd   (%rsp), %xmm1
    mulsd   %xmm0, %xmm1                /* rho_L N_L                      */
    movsd   256(%rsp), %xmm2
    subsd   8(%rsp), %xmm2              /* q* - u_L                       */
    mulsd   %xmm2, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 264(%rsp)            /* p*                             */

    /* ---- U*_s ----------------------------------------------- */
    leaq    (%rsp), %rsi
    leaq    320(%rsp), %rdi
    leaq    480(%rsp), %r8
    movl    $2, %ecx
    xorl    %r9d, %r9d                  /* 0 for the L side, 8 for R side */

    .p2align 4
.Lustar_loop:
    movsd   240(%rsp,%r9), %xmm0        /* S_s                            */
    movsd   8(%rsi), %xmm1              /* u_s                            */
    subsd   %xmm1, %xmm0                /* N_s                            */
    movsd   256(%rsp), %xmm2            /* q*                             */
    movsd   240(%rsp,%r9), %xmm3        /* S_s                            */
    subsd   %xmm2, %xmm3                /* D_s = S_s - q*                 */
    movsd   (%rsi), %xmm4
    mulsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4                /* rho N / D                      */
    movsd   %xmm4, (%r8)
    movapd  %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, 8(%r8)               /* (rho N/D) q*                   */
    movapd  %xmm4, %xmm5
    mulsd   16(%rsi), %xmm5
    movsd   %xmm5, 16(%r8)              /* rho v N / D                    */
    movapd  %xmm4, %xmm5
    mulsd   24(%rsi), %xmm5
    movsd   %xmm5, 24(%r8)              /* rho w N / D                    */
    movsd   32(%rdi), %xmm5             /* E_s                            */
    mulsd   %xmm0, %xmm5                /* E_s N_s                        */
    movsd   264(%rsp), %xmm6            /* p*                             */
    mulsd   %xmm2, %xmm6                /* p* q*                          */
    addsd   %xmm6, %xmm5
    movsd   32(%rsi), %xmm6             /* p_s                            */
    mulsd   %xmm1, %xmm6                /* p_s u_s                        */
    subsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 32(%r8)

    addq    $56, %rsi
    addq    $40, %rdi
    addq    $40, %r8
    addq    $8,  %r9
    decl    %ecx
    jnz     .Lustar_loop

    /* ---- Riemann flux choice -------------------------------- */
    movq    176(%rsp), %rax             /* hybrid                         */
    testq   %rax, %rax
    jz      .Lstandard
    movq    (%r14), %rax                /* shock_A                        */
    orq     8(%r14), %rax               /* | shock_B  -> H                */
    jz      .Lstandard

    /* ------------------- hybrid branch ------------------------ */
    movsd   240(%rsp), %xmm0            /* S_L                            */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .LcopyFL                    /* S_L > 0  -> F_L                */
    movsd   248(%rsp), %xmm2            /* S_R                            */
    ucomisd %xmm1, %xmm2
    jb      .LcopyFR                    /* S_L <= 0 and S_R < 0 -> F_R    */

    /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)      */
    movsd   248(%rsp), %xmm0            /* S_R                            */
    movsd   240(%rsp), %xmm1            /* S_L                            */
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                /* S_R - S_L                      */
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3                /* S_R * S_L                      */
    xorl    %r9d, %r9d
.Lhyb_loop:
    movsd   400(%rsp,%r9), %xmm4
    mulsd   %xmm0, %xmm4                /* S_R F_L                        */
    movsd   440(%rsp,%r9), %xmm5
    mulsd   %xmm1, %xmm5                /* S_L F_R                        */
    subsd   %xmm5, %xmm4
    movsd   360(%rsp,%r9), %xmm5
    subsd   320(%rsp,%r9), %xmm5        /* U_R - U_L                      */
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lhyb_loop
    jmp     .Lviscosity

    /* ------------------- standard branch ---------------------- */
.Lstandard:
    movsd   240(%rsp), %xmm0            /* S_L                            */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .LcopyFL                    /* S_L >= 0  -> F_L               */
    movsd   256(%rsp), %xmm2            /* q*                             */
    ucomisd %xmm1, %xmm2
    jae     .Lqpos                      /* q* >= 0                        */
    movsd   248(%rsp), %xmm3            /* S_R                            */
    ucomisd %xmm1, %xmm3
    jae     .Lsrpos                     /* S_R >= 0                       */
    jmp     .LcopyFR                    /* else -> F_R                    */

    /* F = F_L */
.LcopyFL:
    xorl    %r9d, %r9d
.LcopyFL_loop:
    movq    400(%rsp,%r9), %rax
    movq    %rax, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .LcopyFL_loop
    jmp     .Lviscosity

    /* F = F_R */
.LcopyFR:
    xorl    %r9d, %r9d
.LcopyFR_loop:
    movq    440(%rsp,%r9), %rax
    movq    %rax, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .LcopyFR_loop
    jmp     .Lviscosity

    /* F = F_L + S_L (U*_L - U_L) */
.Lqpos:
    movsd   240(%rsp), %xmm0            /* S_L                            */
    xorl    %r9d, %r9d
.Lqpos_loop:
    movsd   480(%rsp,%r9), %xmm1
    subsd   320(%rsp,%r9), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   400(%rsp,%r9), %xmm1
    movsd   %xmm1, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lqpos_loop
    jmp     .Lviscosity

    /* F = F_R + S_R (U*_R - U_R) */
.Lsrpos:
    movsd   248(%rsp), %xmm0            /* S_R                            */
    xorl    %r9d, %r9d
.Lsrpos_loop:
    movsd   520(%rsp,%r9), %xmm1
    subsd   360(%rsp,%r9), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   440(%rsp,%r9), %xmm1
    movsd   %xmm1, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lsrpos_loop
    jmp     .Lviscosity

    /* -------- degenerate state : Riemann flux = 0 -------------- */
.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

    /* =========================================================
       artificial viscosity : FLUX += nu (W_A - W_B)
       ========================================================= */
.Lviscosity:
    movsd   208(%rsp), %xmm0            /* cvisc                          */
    movsd   8(%r12), %xmm1              /* u_A                            */
    subsd   64(%r12), %xmm1             /* u_A - u_B                      */
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1                /* max(u_A-u_B, 0)                */
    mulsd   %xmm1, %xmm0                /* nu                             */

    /* mass */
    movsd   (%r12), %xmm1
    subsd   56(%r12), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r15), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15)

    /* x momentum */
    movsd   (%r12), %xmm1
    mulsd   8(%r12), %xmm1
    movsd   56(%r12), %xmm2
    mulsd   64(%r12), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   8(%r15), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%r15)

    /* y momentum */
    movsd   (%r12), %xmm1
    mulsd   16(%r12), %xmm1
    movsd   56(%r12), %xmm2
    mulsd   72(%r12), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   16(%r15), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 16(%r15)

    /* z momentum */
    movsd   (%r12), %xmm1
    mulsd   24(%r12), %xmm1
    movsd   56(%r12), %xmm2
    mulsd   80(%r12), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   24(%r15), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 24(%r15)

    /* energy : E^v = 0.5 rho |u|^2 + eps */
    movsd   8(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r12), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   (%r12), %xmm1
    mulsd   .Lc05(%rip), %xmm1
    addsd   48(%r12), %xmm1             /* E^v_A                          */

    movsd   64(%r12), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   72(%r12), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   80(%r12), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   56(%r12), %xmm2
    mulsd   .Lc05(%rip), %xmm2
    addsd   104(%r12), %xmm2            /* E^v_B                          */

    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   32(%r15), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r15)

    /* -------- next face --------------------------------------- */
    addq    $56, %r12                   /* next cell A                    */
    addq    $8,  %r14                   /* next shock entry               */
    addq    $40, %r15                   /* next face                      */
    incq    %rbx
    jmp     .Lface_loop

.Lface_done:
    addq    $640, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
.Labs:     .quad 0x7fffffffffffffff, 0x0000000000000000

.Lc1_3:    .double 0.33333333333333333
.Lc7_6:    .double 1.16666666666666667
.Lc11_6:   .double 1.83333333333333333
.Lc5_6:    .double 0.83333333333333333
.Lcn1_6:   .double -0.16666666666666667
.Lcn7_6:   .double -1.16666666666666667
.Lc13_12:  .double 1.08333333333333333
.Lc025:    .double 0.25
.Lc05:     .double 0.5
.LcOne:    .double 1.0
.LcTwo:    .double 2.0
.Lc0p1:    .double 0.1
.Lc0p3:    .double 0.3
.Lc0p6:    .double 0.6
.Lc0p75:   .double 0.75
.Lc0p85:   .double 0.85
.Lc1e36:   .double 1.0e-36
.Lc1e99:   .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
