/*
 * ni_faceflux
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * x86-64, System V, GNU assembler (AT&T syntax), SSE2/AVX only.
 *
 * q   : 7 doubles per cell, cells -3 .. n+2 -> q[7*(i+3)+v]
 *       v = 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eps
 * shock[i+1] -> cell i  (i = -1 .. n)
 * flux[5*f+v] -> face f (f = 0 .. n), v = mass, x-mom, y-mom, z-mom, energy
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $600, %rsp

        movq    %rdi, %rbx              /* n                       */
        movq    %rsi, %r12              /* q                       */
        movq    %rdx, %r13              /* shock                   */
        movq    %r8,  %r15              /* flux                    */
        movsd   %xmm0, 176(%rsp)        /* tiny                    */
        movsd   %xmm1, 184(%rsp)        /* smalldens               */
        movsd   %xmm2, 192(%rsp)        /* smallpres               */
        movsd   %xmm3, 200(%rsp)        /* cvisc                   */
        movq    %rcx, 208(%rsp)         /* hybrid                  */

        leaq    112(%r12), %r12         /* -> base of cell C = -1  */
        leaq    2(%rbx), %r14           /* n+2 cells to walk       */
        xorq    %rbp, %rbp              /* first cell flag         */

/* ===================================================================
 * main loop over cells C = -1 .. n
 *   r12 = base of cell C (56*(C+3) bytes into q)
 *   r13 = &shock[C+1]
 *   r15 = &flux[5*C]  (only used while C >= 0)
 * per cell : flattening factor + Q+/Q- for the 7 variables
 * then (for C >= 0) the flux of face C between A=C-1 and B=C
 * =================================================================== */
.Lcell:

        /* ---------------- flattening factor f_C ---------------- */
        movsd   88(%r12), %xmm0         /* p_{C+1}                 */
        subsd   -24(%r12), %xmm0        /* - p_{C-1}               */
        andpd   .Lc_abs(%rip), %xmm0
        movsd   %xmm0, 216(%rsp)        /* dp                      */
        movsd   144(%r12), %xmm1        /* p_{C+2}                 */
        subsd   -80(%r12), %xmm1        /* - p_{C-2}               */
        andpd   .Lc_abs(%rip), %xmm1
        maxsd   .Lc_eta(%rip), %xmm1    /* max(1e-99, .)           */
        divsd   %xmm1, %xmm0            /* b                       */
        movsd   40(%r12), %xmm2         /* gamma_C                 */
        mulsd   32(%r12), %xmm2         /* * p_C                   */
        movsd   216(%rsp), %xmm3        /* dp                      */
        divsd   %xmm2, %xmm3            /* Z                       */
        movsd   .Lc_085(%rip), %xmm4
        subsd   %xmm0, %xmm4            /* 0.85 - b                */
        divsd   .Lc_01(%rip), %xmm4
        minsd   .Lc_one(%rip), %xmm4
        maxsd   .Lc_zero(%rip), %xmm4   /* a                       */
        movsd   64(%r12), %xmm5         /* u_{C+1}                 */
        ucomisd 8(%r12), %xmm5          /* vs u_C                  */
        jae     .Lflat1
        movsd   .Lc_075(%rip), %xmm5
        subsd   %xmm3, %xmm5            /* 0.75 - Z                */
        mulsd   .Lc_two(%rip), %xmm5    /* / 0.5                   */
        minsd   .Lc_one(%rip), %xmm5
        maxsd   %xmm4, %xmm5            /* max(a, .)               */
        movsd   %xmm5, 216(%rsp)        /* f                       */
        jmp     .Lflatdone
.Lflat1:
        movsd   .Lc_one(%rip), %xmm5
        movsd   %xmm5, 216(%rsp)
.Lflatdone:

        /* ------------ WENO5 reconstruction, v = 0..6 ------------ */
        xorq    %r11, %r11              /* r11 = 8*v               */
.Lvar:
        /* a=q_{-2}  b=q_{-1}  c=q_0  d=q_1  e=q_2 */
        movsd   -112(%r12,%r11), %xmm0
        movsd   -56(%r12,%r11), %xmm1
        movsd   (%r12,%r11), %xmm2
        movsd   56(%r12,%r11), %xmm3
        movsd   112(%r12,%r11), %xmm4

        /* beta1 */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5            /* 2 b                     */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_13o12(%rip), %xmm6
        movsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm7            /* 4 b                     */
        movsd   %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   .Lc_three(%rip), %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm6            /* beta1                   */
        /* beta2 */
        movsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm7            /* 2 c                     */
        movsd   %xmm1, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc_13o12(%rip), %xmm8
        movsd   %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lc_quarter(%rip), %xmm9
        addsd   %xmm9, %xmm8            /* beta2                   */
        /* beta3 */
        movsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm9            /* 2 d                     */
        movsd   %xmm2, %xmm10
        subsd   %xmm9, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .Lc_13o12(%rip), %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .Lc_three(%rip), %xmm11
        movsd   %xmm3, %xmm12
        mulsd   .Lc_four(%rip), %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .Lc_quarter(%rip), %xmm11
        addsd   %xmm11, %xmm10          /* beta3                   */

        /* tau5 */
        movsd   %xmm6, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .Lc_abs(%rip), %xmm11   /* tau5                    */

        /* tau5 / (beta_k + 1e-36) and 1 + .                       */
        movsd   %xmm6, %xmm12
        addsd   .Lc_1em36(%rip), %xmm12
        movsd   %xmm11, %xmm13
        divsd   %xmm12, %xmm13
        movsd   %xmm8, %xmm12
        addsd   .Lc_1em36(%rip), %xmm12
        movsd   %xmm11, %xmm14
        divsd   %xmm12, %xmm14
        movsd   %xmm10, %xmm12
        addsd   .Lc_1em36(%rip), %xmm12
        movsd   %xmm11, %xmm15
        divsd   %xmm12, %xmm15
        addsd   .Lc_one(%rip), %xmm13   /* s1                      */
        addsd   .Lc_one(%rip), %xmm14   /* s2                      */
        addsd   .Lc_one(%rip), %xmm15   /* s3                      */

        /* alphas (+) : 0.1, 0.6, 0.3 ; (-) : 0.3, 0.6, 0.1        */
        movsd   %xmm13, %xmm5
        mulsd   .Lc_0p1(%rip), %xmm5    /* aP1                     */
        movsd   %xmm14, %xmm6
        mulsd   .Lc_0p6(%rip), %xmm6    /* aP2 = aM2               */
        movsd   %xmm15, %xmm7
        mulsd   .Lc_0p3(%rip), %xmm7    /* aP3                     */
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8            /* sum alpha+              */
        movsd   %xmm13, %xmm9
        mulsd   .Lc_0p3(%rip), %xmm9    /* aM1                     */
        movsd   %xmm15, %xmm10
        mulsd   .Lc_0p1(%rip), %xmm10   /* aM3                     */
        movsd   %xmm9, %xmm12
        addsd   %xmm6, %xmm12
        addsd   %xmm10, %xmm12          /* sum alpha-              */

        /* omegas */
        divsd   %xmm8, %xmm5            /* oP1                     */
        movsd   %xmm6, %xmm13
        divsd   %xmm8, %xmm13           /* oP2                     */
        divsd   %xmm8, %xmm7            /* oP3                     */
        divsd   %xmm12, %xmm9           /* oM1                     */
        movsd   %xmm6, %xmm14
        divsd   %xmm12, %xmm14          /* oM2                     */
        divsd   %xmm12, %xmm10          /* oM3                     */

        /* P1 oP1 + P2 oP2 + P3 oP3                                */
        movsd   %xmm0, %xmm11
        mulsd   .Lc_1o3(%rip), %xmm11
        movsd   %xmm1, %xmm15
        mulsd   .Lc_7o6(%rip), %xmm15
        subsd   %xmm15, %xmm11
        movsd   %xmm2, %xmm15
        mulsd   .Lc_11o6(%rip), %xmm15
        addsd   %xmm15, %xmm11          /* P1                      */
        mulsd   %xmm5, %xmm11
        movsd   %xmm11, %xmm12          /* sumP                    */

        movsd   %xmm1, %xmm11
        mulsd   .Lc_1o6(%rip), %xmm11
        movsd   .Lc_zero(%rip), %xmm15
        subsd   %xmm11, %xmm15
        movsd   %xmm2, %xmm11
        mulsd   .Lc_5o6(%rip), %xmm11
        addsd   %xmm11, %xmm15
        movsd   %xmm3, %xmm11
        mulsd   .Lc_1o3(%rip), %xmm11
        addsd   %xmm11, %xmm15          /* P2                      */
        mulsd   %xmm13, %xmm15
        addsd   %xmm15, %xmm12

        movsd   %xmm2, %xmm11
        mulsd   .Lc_1o3(%rip), %xmm11
        movsd   %xmm3, %xmm15
        mulsd   .Lc_5o6(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movsd   %xmm4, %xmm15
        mulsd   .Lc_1o6(%rip), %xmm15
        subsd   %xmm15, %xmm11          /* P3                      */
        mulsd   %xmm7, %xmm11
        addsd   %xmm11, %xmm12          /* sumP finished           */

        /* M1 oM1 + M2 oM2 + M3 oM3                                */
        movsd   %xmm0, %xmm11
        mulsd   .Lc_1o6(%rip), %xmm11
        movsd   .Lc_zero(%rip), %xmm15
        subsd   %xmm11, %xmm15
        movsd   %xmm1, %xmm11
        mulsd   .Lc_5o6(%rip), %xmm11
        addsd   %xmm11, %xmm15
        movsd   %xmm2, %xmm11
        mulsd   .Lc_1o3(%rip), %xmm11
        addsd   %xmm11, %xmm15          /* M1                      */
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, %xmm8           /* sumM                    */

        movsd   %xmm1, %xmm11
        mulsd   .Lc_1o3(%rip), %xmm11
        movsd   %xmm2, %xmm15
        mulsd   .Lc_5o6(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movsd   %xmm3, %xmm15
        mulsd   .Lc_1o6(%rip), %xmm15
        subsd   %xmm15, %xmm11          /* M2                      */
        mulsd   %xmm14, %xmm11
        addsd   %xmm11, %xmm8

        movsd   %xmm2, %xmm11
        mulsd   .Lc_11o6(%rip), %xmm11
        movsd   %xmm3, %xmm15
        mulsd   .Lc_7o6(%rip), %xmm15
        subsd   %xmm15, %xmm11
        movsd   %xmm4, %xmm15
        mulsd   .Lc_1o3(%rip), %xmm15
        addsd   %xmm15, %xmm11          /* M3                      */
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm8           /* sumM finished           */

        /* q+ = f*sumP + (1-f)*q0   ,  q- = f*sumM + (1-f)*q0      */
        movsd   216(%rsp), %xmm9        /* f                       */
        movsd   .Lc_one(%rip), %xmm10
        subsd   %xmm9, %xmm10           /* 1-f                     */
        movsd   %xmm2, %xmm11
        mulsd   %xmm10, %xmm11          /* (1-f) q0                */
        movsd   %xmm12, %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm11, %xmm13          /* q+                      */
        movsd   %xmm8, %xmm14
        mulsd   %xmm9, %xmm14
        addsd   %xmm11, %xmm14          /* q-                      */

        /* safeguard: (q+ - q0)(q0 - q-) <= 0 -> both = q0         */
        movsd   %xmm13, %xmm15
        subsd   %xmm2, %xmm15
        movsd   %xmm2, %xmm5
        subsd   %xmm14, %xmm5
        mulsd   %xmm5, %xmm15
        ucomisd .Lc_zero(%rip), %xmm15
        jp      .Lstoreboth
        jbe     .Lstorezero
.Lstoreboth:
        movsd   %xmm13, (%rsp,%r11)     /* Q+ of cell C            */
        movsd   %xmm14, 56(%rsp,%r11)   /* Q- of cell C            */
        jmp     .Lvarnext
.Lstorezero:
        movsd   %xmm2, (%rsp,%r11)
        movsd   %xmm2, 56(%rsp,%r11)
.Lvarnext:
        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lvar

        /* ---- face flux of face C (A = C-1, B = C) ---- */
        testq   %rbp, %rbp
        jz      .Lnoface

        /* V_L = Q+_{C-1} is at 112(%rsp), V_R = Q-_C at 56(%rsp) */

        /* densities and pressures are floored */
        movsd   112(%rsp), %xmm0        /* rho_L                   */
        maxsd   184(%rsp), %xmm0        /* vs smalldens            */
        movsd   %xmm0, 112(%rsp)
        movsd   144(%rsp), %xmm1        /* p_L                     */
        maxsd   192(%rsp), %xmm1        /* vs smallpres            */
        movsd   %xmm1, 144(%rsp)
        movsd   56(%rsp), %xmm0         /* rho_R                   */
        maxsd   184(%rsp), %xmm0
        movsd   %xmm0, 56(%rsp)
        movsd   88(%rsp), %xmm1         /* p_R                     */
        maxsd   192(%rsp), %xmm1
        movsd   %xmm1, 88(%rsp)

        /* if any state is below tiny -> zero Riemann flux        */
        movsd   176(%rsp), %xmm7        /* tau = tiny              */
        movsd   112(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lzero_flux
        movsd   144(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lzero_flux
        movsd   56(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lzero_flux
        movsd   88(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lzero_flux

        /* sound speeds */
        movsd   152(%rsp), %xmm0        /* gamma_L                 */
        mulsd   144(%rsp), %xmm0
        divsd   112(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 400(%rsp)        /* c_L                     */
        movsd   96(%rsp), %xmm0         /* gamma_R                 */
        mulsd   88(%rsp), %xmm0
        divsd   56(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 408(%rsp)        /* c_R                     */

        /* S_L , S_R */
        movsd   120(%rsp), %xmm0        /* u_L                     */
        subsd   400(%rsp), %xmm0
        movsd   64(%rsp), %xmm1         /* u_R                     */
        subsd   408(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 416(%rsp)        /* S_L                     */
        movsd   120(%rsp), %xmm0
        addsd   400(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        addsd   408(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 424(%rsp)        /* S_R                     */

        /* U_L and F_L :  U=(rho,rho u,rho v,rho w,E)              */
        /*                F=(rho u, rho u^2+p, rho u v, rho u w,   */
        /*                   (E+p) u)                               */
        movsd   112(%rsp), %xmm0        /* rho_L                   */
        movsd   %xmm0, 296(%rsp)        /* U_L[0]                  */
        movsd   120(%rsp), %xmm1        /* u_L                     */
        mulsd   %xmm1, %xmm0            /* rho_L u_L               */
        movsd   %xmm0, 304(%rsp)        /* U_L[1]                  */
        movsd   %xmm0, 216(%rsp)        /* F_L[0]                  */
        movsd   112(%rsp), %xmm2
        mulsd   128(%rsp), %xmm2        /* rho_L v_L               */
        movsd   %xmm2, 312(%rsp)        /* U_L[2]                  */
        movsd   112(%rsp), %xmm3
        mulsd   136(%rsp), %xmm3        /* rho_L w_L               */
        movsd   %xmm3, 320(%rsp)        /* U_L[3]                  */
        movsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4            /* rho_L u_L^2             */
        addsd   144(%rsp), %xmm4
        movsd   %xmm4, 224(%rsp)        /* F_L[1]                  */
        movsd   %xmm0, %xmm4
        mulsd   128(%rsp), %xmm4
        movsd   %xmm4, 232(%rsp)        /* F_L[2]                  */
        movsd   %xmm0, %xmm4
        mulsd   136(%rsp), %xmm4
        movsd   %xmm4, 240(%rsp)        /* F_L[3]                  */
        movsd   %xmm1, %xmm5
        mulsd   %xmm5, %xmm5            /* u^2                     */
        movsd   128(%rsp), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   136(%rsp), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   112(%rsp), %xmm5
        mulsd   .Lc_half(%rip), %xmm5
        addsd   160(%rsp), %xmm5        /* E_L                     */
        movsd   %xmm5, 328(%rsp)        /* U_L[4]                  */
        addsd   144(%rsp), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 248(%rsp)        /* F_L[4]                  */

        /* U_R and F_R */
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 336(%rsp)        /* U_R[0]                  */
        movsd   64(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 344(%rsp)        /* U_R[1]                  */
        movsd   %xmm0, 256(%rsp)        /* F_R[0]                  */
        movsd   56(%rsp), %xmm2
        mulsd   72(%rsp), %xmm2
        movsd   %xmm2, 352(%rsp)        /* U_R[2]                  */
        movsd   56(%rsp), %xmm3
        mulsd   80(%rsp), %xmm3
        movsd   %xmm3, 360(%rsp)        /* U_R[3]                  */
        movsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   88(%rsp), %xmm4
        movsd   %xmm4, 264(%rsp)        /* F_R[1]                  */
        movsd   %xmm0, %xmm4
        mulsd   72(%rsp), %xmm4
        movsd   %xmm4, 272(%rsp)        /* F_R[2]                  */
        movsd   %xmm0, %xmm4
        mulsd   80(%rsp), %xmm4
        movsd   %xmm4, 280(%rsp)        /* F_R[3]                  */
        movsd   %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movsd   72(%rsp), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   80(%rsp), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   56(%rsp), %xmm5
        mulsd   .Lc_half(%rip), %xmm5
        addsd   104(%rsp), %xmm5
        movsd   %xmm5, 368(%rsp)        /* U_R[4]                  */
        addsd   88(%rsp), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 288(%rsp)        /* F_R[4]                  */

        /* hybrid / HLL choice */
        cmpq    $0, 208(%rsp)
        je      .Lriemann
        cmpq    $0, -8(%r13)            /* shock[A]                */
        jne     .Lhybrid
        cmpq    $0, 0(%r13)             /* shock[B]                */
        jne     .Lhybrid

.Lriemann:
        /* N_s = S_s - u_s */
        movsd   416(%rsp), %xmm0
        subsd   120(%rsp), %xmm0
        movsd   %xmm0, 448(%rsp)        /* N_L                     */
        movsd   424(%rsp), %xmm0
        subsd   64(%rsp), %xmm0
        movsd   %xmm0, 456(%rsp)        /* N_R                     */
        /* q* */
        movsd   56(%rsp), %xmm0
        mulsd   64(%rsp), %xmm0
        mulsd   456(%rsp), %xmm0
        movsd   112(%rsp), %xmm1
        mulsd   120(%rsp), %xmm1
        mulsd   448(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        addsd   144(%rsp), %xmm0
        subsd   88(%rsp), %xmm0         /* numerator               */
        movsd   56(%rsp), %xmm1
        mulsd   456(%rsp), %xmm1
        movsd   112(%rsp), %xmm2
        mulsd   448(%rsp), %xmm2
        subsd   %xmm2, %xmm1            /* denominator             */
        divsd   %xmm1, %xmm0
        movsd   %xmm0, 432(%rsp)        /* q*                      */
        /* p* */
        movsd   112(%rsp), %xmm1
        mulsd   448(%rsp), %xmm1
        movsd   432(%rsp), %xmm2
        subsd   120(%rsp), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   144(%rsp), %xmm1
        movsd   %xmm1, 440(%rsp)        /* p*                      */

        /* selection */
        movsd   416(%rsp), %xmm7
        ucomisd .Lc_zero(%rip), %xmm7
        jae     .Lout_FL
        movsd   432(%rsp), %xmm7
        ucomisd .Lc_zero(%rip), %xmm7
        jae     .Lout_corrL
        movsd   424(%rsp), %xmm7
        ucomisd .Lc_zero(%rip), %xmm7
        jae     .Lout_corrR
        jmp     .Lout_FR

/* ---------------- hybrid (HLL) flux selection ---------------- */
.Lhybrid:
        movsd   416(%rsp), %xmm7
        ucomisd .Lc_zero(%rip), %xmm7
        ja      .Lout_FL                /* S_L > 0                 */
        movsd   424(%rsp), %xmm7
        ucomisd .Lc_zero(%rip), %xmm7
        jb      .Lout_FR                /* S_R < 0                 */
        /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
        leaq    216(%rsp), %rax         /* F_L                     */
        leaq    256(%rsp), %rdx         /* F_R                     */
        leaq    296(%rsp), %rsi         /* U_L                     */
        leaq    336(%rsp), %rdi         /* U_R                     */
        movsd   416(%rsp), %xmm6
        movsd   424(%rsp), %xmm7
        movsd   %xmm7, %xmm8
        subsd   %xmm6, %xmm8            /* S_R - S_L               */
        movsd   %xmm7, %xmm9
        mulsd   %xmm6, %xmm9            /* S_R S_L                 */
        xorq    %r11, %r11
.Lhyloop:
        movsd   (%rax,%r11), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   (%rdx,%r11), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   (%rdi,%r11), %xmm2
        subsd   (%rsi,%r11), %xmm2
        mulsd   %xmm9, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lhyloop
        jmp     .Lvisc

/* ---------------- output branches ---------------- */
.Lout_FL:
        movsd   216(%rsp), %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   224(%rsp), %xmm0
        movsd   %xmm0, 8(%r15)
        movsd   232(%rsp), %xmm0
        movsd   %xmm0, 16(%r15)
        movsd   240(%rsp), %xmm0
        movsd   %xmm0, 24(%r15)
        movsd   248(%rsp), %xmm0
        movsd   %xmm0, 32(%r15)
        jmp     .Lvisc

.Lout_FR:
        movsd   256(%rsp), %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   264(%rsp), %xmm0
        movsd   %xmm0, 8(%r15)
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 16(%r15)
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 24(%r15)
        movsd   288(%rsp), %xmm0
        movsd   %xmm0, 32(%r15)
        jmp     .Lvisc

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)
        jmp     .Lvisc

/* F = F_L + S_L (U*_L - U_L) */
.Lout_corrL:
        movsd   416(%rsp), %xmm0
        subsd   432(%rsp), %xmm0
        movsd   %xmm0, 464(%rsp)        /* D_L = S_L - q*          */
        movsd   416(%rsp), %xmm0
        subsd   120(%rsp), %xmm0
        movsd   %xmm0, 448(%rsp)        /* N_L                     */
        movsd   112(%rsp), %xmm0
        mulsd   448(%rsp), %xmm0
        divsd   464(%rsp), %xmm0        /* rho N / D               */
        movsd   %xmm0, %xmm1
        mulsd   432(%rsp), %xmm1
        movsd   112(%rsp), %xmm2
        mulsd   128(%rsp), %xmm2
        mulsd   448(%rsp), %xmm2
        divsd   464(%rsp), %xmm2
        movsd   112(%rsp), %xmm3
        mulsd   136(%rsp), %xmm3
        mulsd   448(%rsp), %xmm3
        divsd   464(%rsp), %xmm3
        movsd   328(%rsp), %xmm4
        mulsd   448(%rsp), %xmm4
        movsd   440(%rsp), %xmm5
        mulsd   432(%rsp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   144(%rsp), %xmm5
        mulsd   120(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   464(%rsp), %xmm4

        movsd   %xmm0, %xmm5
        subsd   112(%rsp), %xmm5
        mulsd   416(%rsp), %xmm5
        addsd   216(%rsp), %xmm5
        movsd   %xmm5, 0(%r15)
        movsd   %xmm1, %xmm5
        subsd   304(%rsp), %xmm5
        mulsd   416(%rsp), %xmm5
        addsd   224(%rsp), %xmm5
        movsd   %xmm5, 8(%r15)
        movsd   %xmm2, %xmm5
        subsd   312(%rsp), %xmm5
        mulsd   416(%rsp), %xmm5
        addsd   232(%rsp), %xmm5
        movsd   %xmm5, 16(%r15)
        movsd   %xmm3, %xmm5
        subsd   320(%rsp), %xmm5
        mulsd   416(%rsp), %xmm5
        addsd   240(%rsp), %xmm5
        movsd   %xmm5, 24(%r15)
        movsd   %xmm4, %xmm5
        subsd   328(%rsp), %xmm5
        mulsd   416(%rsp), %xmm5
        addsd   248(%rsp), %xmm5
        movsd   %xmm5, 32(%r15)
        jmp     .Lvisc

/* F = F_R + S_R (U*_R - U_R) */
.Lout_corrR:
        movsd   424(%rsp), %xmm0
        subsd   432(%rsp), %xmm0
        movsd   %xmm0, 472(%rsp)        /* D_R                     */
        movsd   424(%rsp), %xmm0
        subsd   64(%rsp), %xmm0
        movsd   %xmm0, 456(%rsp)        /* N_R                     */
        movsd   56(%rsp), %xmm0
        mulsd   456(%rsp), %xmm0
        divsd   472(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        mulsd   432(%rsp), %xmm1
        movsd   56(%rsp), %xmm2
        mulsd   72(%rsp), %xmm2
        mulsd   456(%rsp), %xmm2
        divsd   472(%rsp), %xmm2
        movsd   56(%rsp), %xmm3
        mulsd   80(%rsp), %xmm3
        mulsd   456(%rsp), %xmm3
        divsd   472(%rsp), %xmm3
        movsd   368(%rsp), %xmm4
        mulsd   456(%rsp), %xmm4
        movsd   440(%rsp), %xmm5
        mulsd   432(%rsp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   88(%rsp), %xmm5
        mulsd   64(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   472(%rsp), %xmm4

        movsd   %xmm0, %xmm5
        subsd   56(%rsp), %xmm5
        mulsd   424(%rsp), %xmm5
        addsd   256(%rsp), %xmm5
        movsd   %xmm5, 0(%r15)
        movsd   %xmm1, %xmm5
        subsd   344(%rsp), %xmm5
        mulsd   424(%rsp), %xmm5
        addsd   264(%rsp), %xmm5
        movsd   %xmm5, 8(%r15)
        movsd   %xmm2, %xmm5
        subsd   352(%rsp), %xmm5
        mulsd   424(%rsp), %xmm5
        addsd   272(%rsp), %xmm5
        movsd   %xmm5, 16(%r15)
        movsd   %xmm3, %xmm5
        subsd   360(%rsp), %xmm5
        mulsd   424(%rsp), %xmm5
        addsd   280(%rsp), %xmm5
        movsd   %xmm5, 24(%r15)
        movsd   %xmm4, %xmm5
        subsd   368(%rsp), %xmm5
        mulsd   424(%rsp), %xmm5
        addsd   288(%rsp), %xmm5
        movsd   %xmm5, 32(%r15)
        jmp     .Lvisc

/* ---------------- artificial viscosity ---------------- */
.Lvisc:
        /* nu = cvisc * max(u_A - u_B, 0)  with raw cell values     */
        /* A = cell C-1 (offset -56), B = cell C (offset 0)         */
        movsd   -48(%r12), %xmm0        /* u_A                     */
        subsd   8(%r12), %xmm0          /* u_A - u_B               */
        maxsd   .Lc_zero(%rip), %xmm0
        mulsd   200(%rsp), %xmm0        /* nu                      */

        /* mass */
        movsd   -56(%r12), %xmm1
        subsd   (%r12), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   0(%r15), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 0(%r15)

        /* x momentum : rho_A u_A - rho_B u_B */
        movsd   -56(%r12), %xmm1
        mulsd   -48(%r12), %xmm1
        movsd   (%r12), %xmm2
        mulsd   8(%r12), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   8(%r15), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 8(%r15)

        /* y momentum */
        movsd   -56(%r12), %xmm1
        mulsd   -40(%r12), %xmm1
        movsd   (%r12), %xmm2
        mulsd   16(%r12), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   16(%r15), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 16(%r15)

        /* z momentum */
        movsd   -56(%r12), %xmm1
        mulsd   -32(%r12), %xmm1
        movsd   (%r12), %xmm2
        mulsd   24(%r12), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   24(%r15), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 24(%r15)

        /* energy : E^v_A - E^v_B */
        movsd   -48(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r12), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%r12), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   -56(%r12), %xmm1
        mulsd   .Lc_half(%rip), %xmm1
        addsd   -8(%r12), %xmm1         /* E^v_A                   */
        movsd   8(%r12), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r12), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r12), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%r12), %xmm2
        mulsd   .Lc_half(%rip), %xmm2
        addsd   48(%r12), %xmm2         /* E^v_B                   */
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   32(%r15), %xmm6
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 32(%r15)

        addq    $40, %r15               /* next face               */

.Lnoface:
        /* current Q+ becomes the previous one */
        movsd   0(%rsp), %xmm0
        movsd   %xmm0, 112(%rsp)
        movsd   8(%rsp), %xmm0
        movsd   %xmm0, 120(%rsp)
        movsd   16(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   24(%rsp), %xmm0
        movsd   %xmm0, 136(%rsp)
        movsd   32(%rsp), %xmm0
        movsd   %xmm0, 144(%rsp)
        movsd   40(%rsp), %xmm0
        movsd   %xmm0, 152(%rsp)
        movsd   48(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)

        movq    $1, %rbp
        addq    $56, %r12               /* next cell               */
        addq    $8, %r13                /* next shock entry        */
        decq    %r14
        jnz     .Lcell

        addq    $600, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ---------------- constants ---------------- */
        .section .rodata
        .p2align 4
.Lc_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.Lc_zero:   .double 0.0
.Lc_one:    .double 1.0
.Lc_two:    .double 2.0
.Lc_three:  .double 3.0
.Lc_four:   .double 4.0
.Lc_half:   .double 0.5
.Lc_quarter:.double 0.25
.Lc_1o3:    .double 0.3333333333333333
.Lc_1o6:    .double 0.16666666666666666
.Lc_5o6:    .double 0.8333333333333334
.Lc_7o6:    .double 1.1666666666666667
.Lc_11o6:   .double 1.8333333333333333
.Lc_13o12:  .double 1.0833333333333333
.Lc_0p1:    .double 0.1
.Lc_0p3:    .double 0.3
.Lc_0p6:    .double 0.6
.Lc_085:    .double 0.85
.Lc_075:    .double 0.75
.Lc_01:     .double 0.1
.Lc_1em36:  .double 1.0E-36
.Lc_eta:    .double 1.0E-99

        .section .note.GNU-stack,"",@progbits
