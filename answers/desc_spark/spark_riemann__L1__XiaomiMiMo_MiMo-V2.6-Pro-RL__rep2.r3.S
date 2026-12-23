/*
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 *  HLLC / HLLE flux solver for the 5-component Euler flux
 *  (mass, x-momentum, y-momentum, z-momentum, energy).
 *
 *  System V AMD64:  rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *                   r8  = hybrid, xmm0 = tiny, r9 = flux.
 *
 *  Face f (0 .. n):
 *     L = qp of cell f-1 = qp + 7*f         (7 doubles per cell)
 *     R = qm of cell f   = qm + 7*(f+1)
 *     shock of cell f-1 = shock[f],  shock of cell f = shock[f+1]
 *
 *  Scratch frame (rsp-relative), 384 bytes:
 *      0   ..  55 : L state  (rho,u,v,w,p,gamma,re)   slots 0,8,16,24,32,40,48
 *     56   .. 111 : R state
 *    112   .. 151 : U_L[5]      152 .. 191 : F_L[5]
 *    192   .. 231 : U_R[5]      232 .. 271 : F_R[5]
 *    272 : c_L     280 : c_R     288 : SL     296 : SR
 *    304 : qs      312 : ps      320 : S
 *    328 : nu (HLLC) / (SR-SL) (HLLE)
 *    336 : d
 *    344 .. 383 : Us[5]
 */

        .section        .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        subq    $384, %rsp

        movsd   %xmm0, %xmm15           /* xmm15 = tiny (whole loop) */
        xorpd   %xmm0, %xmm0            /* xmm0  = 0.0  (whole loop) */

        /* The main loop reads the L state through %rsi and the R state
         * through %rdx.  L comes from qp, R comes from qm, so the two
         * argument pointers must be exchanged here. */
        movq    %rsi, %rax              /* rax = qm                  */
        movq    %rdx, %rsi              /* rsi = qp   (L source)     */
        movq    %rax, %rdx              /* rdx = qm   (R source)     */
        movq    %rcx, %rax              /* rax = &shock[0]           */
        addq    $56, %rdx               /* R of face 0 = qm + 7*1    */
        leaq    1(%rdi), %r10           /* number of faces = n + 1   */

        .p2align 4
.Lface:
        /* ---- L = qp of cell f-1 ---- */
        movsd   0(%rsi),  %xmm1
        movsd   %xmm1, 0(%rsp)          /* rho_L */
        movsd   8(%rsi),  %xmm1
        movsd   %xmm1, 8(%rsp)          /* u_L   */
        movsd   16(%rsi), %xmm1
        movsd   %xmm1, 16(%rsp)         /* v_L   */
        movsd   24(%rsi), %xmm1
        movsd   %xmm1, 24(%rsp)         /* w_L   */
        movsd   32(%rsi), %xmm1
        movsd   %xmm1, 32(%rsp)         /* p_L   */
        movsd   40(%rsi), %xmm1
        movsd   %xmm1, 40(%rsp)         /* gam_L */
        movsd   48(%rsi), %xmm1
        movsd   %xmm1, 48(%rsp)         /* re_L  */

        /* ---- R = qm of cell f ---- */
        movsd   0(%rdx),  %xmm1
        movsd   %xmm1, 56(%rsp)         /* rho_R */
        movsd   8(%rdx),  %xmm1
        movsd   %xmm1, 64(%rsp)         /* u_R   */
        movsd   16(%rdx), %xmm1
        movsd   %xmm1, 72(%rsp)         /* v_R   */
        movsd   24(%rdx), %xmm1
        movsd   %xmm1, 80(%rsp)         /* w_R   */
        movsd   32(%rdx), %xmm1
        movsd   %xmm1, 88(%rsp)         /* p_R   */
        movsd   40(%rdx), %xmm1
        movsd   %xmm1, 96(%rsp)         /* gam_R */
        movsd   48(%rdx), %xmm1
        movsd   %xmm1, 104(%rsp)        /* re_R  */

        /* ---- 0 < rho/p < tiny  =>  zero flux ---- */
        movsd   0(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jbe     .Lg2
        comisd  %xmm15, %xmm1
        jb      .Lzero
.Lg2:
        movsd   56(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jbe     .Lg3
        comisd  %xmm15, %xmm1
        jb      .Lzero
.Lg3:
        movsd   32(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jbe     .Lg4
        comisd  %xmm15, %xmm1
        jb      .Lzero
.Lg4:
        movsd   88(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jbe     .Lg5
        comisd  %xmm15, %xmm1
        jb      .Lzero
.Lg5:

        /* ---- sound speeds ---- */
        movsd   40(%rsp), %xmm1         /* gam_L */
        mulsd   32(%rsp), %xmm1         /* * p_L */
        divsd   0(%rsp), %xmm1          /* / rho_L */
        sqrtsd  %xmm1, %xmm1            /* c_L */
        movsd   %xmm1, 272(%rsp)

        movsd   96(%rsp), %xmm1         /* gam_R */
        mulsd   88(%rsp), %xmm1         /* * p_R */
        divsd   56(%rsp), %xmm1         /* / rho_R */
        sqrtsd  %xmm1, %xmm1            /* c_R */
        movsd   %xmm1, 280(%rsp)

        /* ---- SL = min(u_L-c_L, u_R-c_R), SR = max(u_L+c_L, u_R+c_R) ---- */
        movsd   8(%rsp), %xmm1          /* u_L */
        subsd   272(%rsp), %xmm1        /* u_L - c_L */
        movsd   64(%rsp), %xmm2         /* u_R */
        subsd   280(%rsp), %xmm2        /* u_R - c_R */
        minsd   %xmm2, %xmm1
        movsd   %xmm1, 288(%rsp)        /* SL */

        movsd   8(%rsp), %xmm1
        addsd   272(%rsp), %xmm1        /* u_L + c_L */
        movsd   64(%rsp), %xmm2
        addsd   280(%rsp), %xmm2        /* u_R + c_R */
        maxsd   %xmm2, %xmm1
        movsd   %xmm1, 296(%rsp)        /* SR */

        /* ================= U_L , F_L ================= */
        movsd   8(%rsp), %xmm1          /* u_L */
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2            /* u^2 */
        movsd   16(%rsp), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm2
        movsd   24(%rsp), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm2            /* u^2+v^2+w^2 */
        movsd   .Lhalf(%rip), %xmm4
        mulsd   0(%rsp), %xmm4          /* 0.5*rho_L */
        mulsd   %xmm2, %xmm4            /* 0.5*rho*(u^2+v^2+w^2) */
        addsd   48(%rsp), %xmm4         /* + re_L = E_L */
        movsd   %xmm4, 144(%rsp)        /* U_L[4] */

        movsd   0(%rsp), %xmm2          /* rho_L */
        movsd   %xmm2, 112(%rsp)        /* U_L[0] */
        mulsd   %xmm1, %xmm2            /* rho_L*u_L */
        movsd   %xmm2, 120(%rsp)        /* U_L[1] */
        movsd   %xmm2, 152(%rsp)        /* F_L[0] */
        movsd   0(%rsp), %xmm3
        mulsd   16(%rsp), %xmm3
        movsd   %xmm3, 128(%rsp)        /* U_L[2] */
        movsd   0(%rsp), %xmm3
        mulsd   24(%rsp), %xmm3
        movsd   %xmm3, 136(%rsp)        /* U_L[3] */
        movsd   %xmm2, %xmm3
        mulsd   %xmm1, %xmm3            /* rho*u*u */
        addsd   32(%rsp), %xmm3         /* + p_L */
        movsd   %xmm3, 160(%rsp)        /* F_L[1] */
        movsd   %xmm2, %xmm3
        mulsd   16(%rsp), %xmm3
        movsd   %xmm3, 168(%rsp)        /* F_L[2] */
        movsd   %xmm2, %xmm3
        mulsd   24(%rsp), %xmm3
        movsd   %xmm3, 176(%rsp)        /* F_L[3] */
        movsd   %xmm4, %xmm3            /* E_L */
        addsd   32(%rsp), %xmm3         /* E_L + p_L */
        mulsd   %xmm1, %xmm3            /* * u_L */
        movsd   %xmm3, 184(%rsp)        /* F_L[4] */

        /* ================= U_R , F_R ================= */
        movsd   64(%rsp), %xmm1         /* u_R */
        movsd   %xmm1, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   72(%rsp), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm2
        movsd   80(%rsp), %xmm3
        movsd   %xmm3, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm2
        movsd   .Lhalf(%rip), %xmm4
        mulsd   56(%rsp), %xmm4         /* 0.5*rho_R */
        mulsd   %xmm2, %xmm4
        addsd   104(%rsp), %xmm4        /* + re_R = E_R */
        movsd   %xmm4, 224(%rsp)        /* U_R[4] */

        movsd   56(%rsp), %xmm2         /* rho_R */
        movsd   %xmm2, 192(%rsp)        /* U_R[0] */
        mulsd   %xmm1, %xmm2            /* rho_R*u_R */
        movsd   %xmm2, 200(%rsp)        /* U_R[1] */
        movsd   %xmm2, 232(%rsp)        /* F_R[0] */
        movsd   56(%rsp), %xmm3
        mulsd   72(%rsp), %xmm3
        movsd   %xmm3, 208(%rsp)        /* U_R[2] */
        movsd   56(%rsp), %xmm3
        mulsd   80(%rsp), %xmm3
        movsd   %xmm3, 216(%rsp)        /* U_R[3] */
        movsd   %xmm2, %xmm3
        mulsd   %xmm1, %xmm3
        addsd   88(%rsp), %xmm3
        movsd   %xmm3, 240(%rsp)        /* F_R[1] */
        movsd   %xmm2, %xmm3
        mulsd   72(%rsp), %xmm3
        movsd   %xmm3, 248(%rsp)        /* F_R[2] */
        movsd   %xmm2, %xmm3
        mulsd   80(%rsp), %xmm3
        movsd   %xmm3, 256(%rsp)        /* F_R[3] */
        movsd   %xmm4, %xmm3            /* E_R */
        addsd   88(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, 264(%rsp)        /* F_R[4] */

        /* ---- choose HLLE (hybrid + shocked) or HLLC ---- */
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rax)              /* shock of cell f-1 */
        jne     .Lhlle
        cmpq    $0, 8(%rax)             /* shock of cell f   */
        jne     .Lhlle

        /* ==========================================================
         *  HLLC
         * ========================================================== */
        .p2align 4
.Lhllc:
        movsd   288(%rsp), %xmm1        /* SL */
        comisd  %xmm0, %xmm1
        jae     .LcopyFL                /* SL >= 0  ->  F = F_L */

        /* sR = SR - u_R  ,  sL = SL - u_L */
        movsd   296(%rsp), %xmm2        /* SR */
        subsd   64(%rsp), %xmm2         /* sR */
        movsd   288(%rsp), %xmm3        /* SL */
        subsd   8(%rsp), %xmm3          /* sL */

        /* denom = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
        movsd   56(%rsp), %xmm4         /* rho_R */
        mulsd   %xmm2, %xmm4            /* rho_R*(SR-u_R) */
        movsd   0(%rsp), %xmm5          /* rho_L */
        mulsd   %xmm3, %xmm5            /* rho_L*(SL-u_L) */
        subsd   %xmm5, %xmm4            /* denom */

        /* num = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R */
        movsd   56(%rsp), %xmm5         /* rho_R */
        mulsd   64(%rsp), %xmm5         /* rho_R*u_R */
        mulsd   %xmm2, %xmm5            /* rho_R*u_R*(SR-u_R) */
        movsd   0(%rsp), %xmm6          /* rho_L */
        mulsd   8(%rsp), %xmm6          /* rho_L*u_L */
        mulsd   %xmm3, %xmm6            /* rho_L*u_L*(SL-u_L) */
        subsd   %xmm6, %xmm5
        addsd   32(%rsp), %xmm5         /* + p_L */
        subsd   88(%rsp), %xmm5         /* - p_R */
        divsd   %xmm4, %xmm5            /* qs */
        movsd   %xmm5, 304(%rsp)        /* qs */

        /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
        movsd   0(%rsp), %xmm6          /* rho_L */
        mulsd   %xmm3, %xmm6            /* rho_L*(SL-u_L) */
        movsd   %xmm5, %xmm7
        subsd   8(%rsp), %xmm7          /* qs - u_L */
        mulsd   %xmm7, %xmm6            /* rho_L*(SL-u_L)*(qs-u_L) */
        addsd   32(%rsp), %xmm6         /* + p_L = ps */
        movsd   %xmm6, 312(%rsp)        /* ps */

        /* pick the starred side */
        comisd  %xmm0, %xmm5            /* qs ? 0 */
        jae     .LkL
        movsd   296(%rsp), %xmm7        /* SR */
        comisd  %xmm0, %xmm7            /* SR ? 0 */
        jae     .LkR
        jmp     .LcopyFR

.LkL:
        movq    %rsp, %r11              /* K = L */
        leaq    112(%rsp), %rdi         /* U_K block */
        leaq    152(%rsp), %rcx         /* F_K block */
        movsd   288(%rsp), %xmm7
        movsd   %xmm7, 320(%rsp)        /* S = SL */
        jmp     .Lkgo

.LkR:
        leaq    56(%rsp), %r11          /* K = R */
        leaq    192(%rsp), %rdi         /* U_K block */
        leaq    232(%rsp), %rcx         /* F_K block */
        movsd   296(%rsp), %xmm7
        movsd   %xmm7, 320(%rsp)        /* S = SR */

        /* nu = S - u_K ,  d = S - qs
         * Us = (rho_K*nu/d, Us0*qs, rho_K*v_K*nu/d, rho_K*w_K*nu/d,
         *        E_K*nu/d + (ps*qs - p_K*u_K)/d)
         * F  = F_K + S*(Us - U_K)                                     */
        .p2align 4
.Lkgo:
        movsd   320(%rsp), %xmm1        /* S */
        subsd   8(%r11), %xmm1          /* nu = S - u_K */
        movsd   %xmm1, 328(%rsp)        /* nu */

        movsd   320(%rsp), %xmm2        /* S */
        subsd   304(%rsp), %xmm2        /* d = S - qs */
        movsd   %xmm2, 336(%rsp)        /* d */

        /* Us[0] = rho_K*(S-u_K)/d */
        movsd   0(%r11), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        movsd   %xmm3, 344(%rsp)

        /* Us[1] = rho_K*(S-u_K)/d * qs */
        movsd   %xmm3, %xmm4
        mulsd   304(%rsp), %xmm4
        movsd   %xmm4, 352(%rsp)

        /* Us[2] = rho_K*v_K*(S-u_K)/d */
        movsd   0(%r11), %xmm4
        mulsd   16(%r11), %xmm4
        mulsd   %xmm1, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 360(%rsp)

        /* Us[3] = rho_K*w_K*(S-u_K)/d */
        movsd   0(%r11), %xmm4
        mulsd   24(%r11), %xmm4
        mulsd   %xmm1, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 368(%rsp)

        /* Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
        movsd   32(%rdi), %xmm4         /* E_K */
        mulsd   %xmm1, %xmm4
        divsd   %xmm2, %xmm4
        movsd   312(%rsp), %xmm5        /* ps */
        mulsd   304(%rsp), %xmm5        /* ps*qs */
        movsd   32(%r11), %xmm6         /* p_K */
        mulsd   8(%r11), %xmm6          /* p_K*u_K */
        subsd   %xmm6, %xmm5            /* ps*qs - p_K*u_K */
        divsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, 376(%rsp)

        /* F_i = F_K[i] + S*(Us_i - U_K[i]) */
        movsd   344(%rsp), %xmm1
        subsd   0(%rdi), %xmm1
        mulsd   320(%rsp), %xmm1
        addsd   0(%rcx), %xmm1
        movsd   %xmm1, 0(%r9)

        movsd   352(%rsp), %xmm1
        subsd   8(%rdi), %xmm1
        mulsd   320(%rsp), %xmm1
        addsd   8(%rcx), %xmm1
        movsd   %xmm1, 8(%r9)

        movsd   360(%rsp), %xmm1
        subsd   16(%rdi), %xmm1
        mulsd   320(%rsp), %xmm1
        addsd   16(%rcx), %xmm1
        movsd   %xmm1, 16(%r9)

        movsd   368(%rsp), %xmm1
        subsd   24(%rdi), %xmm1
        mulsd   320(%rsp), %xmm1
        addsd   24(%rcx), %xmm1
        movsd   %xmm1, 24(%r9)

        movsd   376(%rsp), %xmm1
        subsd   32(%rdi), %xmm1
        mulsd   320(%rsp), %xmm1
        addsd   32(%rcx), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ==========================================================
         *  HLLE
         * ========================================================== */
        .p2align 4
.Lhlle:
        movsd   288(%rsp), %xmm1        /* SL */
        comisd  %xmm0, %xmm1
        ja      .LcopyFL                /* SL > 0  ->  F_L */
        movsd   296(%rsp), %xmm2        /* SR */
        comisd  %xmm0, %xmm2
        jb      .LcopyFR                /* SR < 0  ->  F_R */

        /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
        movsd   %xmm2, %xmm3
        mulsd   %xmm1, %xmm3            /* SR*SL */
        movsd   %xmm2, %xmm4
        subsd   %xmm1, %xmm4            /* SR - SL */
        movsd   %xmm4, 328(%rsp)        /* denom */

        /* component 0 */
        movsd   152(%rsp), %xmm5
        mulsd   %xmm2, %xmm5            /* SR*F_L[0] */
        movsd   232(%rsp), %xmm6
        mulsd   %xmm1, %xmm6            /* SL*F_R[0] */
        subsd   %xmm6, %xmm5
        movsd   192(%rsp), %xmm6
        subsd   112(%rsp), %xmm6        /* U_R[0]-U_L[0] */
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   328(%rsp), %xmm5
        movsd   %xmm5, 0(%r9)

        /* component 1 */
        movsd   160(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   240(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   200(%rsp), %xmm6
        subsd   120(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   328(%rsp), %xmm5
        movsd   %xmm5, 8(%r9)

        /* component 2 */
        movsd   168(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   248(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   208(%rsp), %xmm6
        subsd   128(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   328(%rsp), %xmm5
        movsd   %xmm5, 16(%r9)

        /* component 3 */
        movsd   176(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   256(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   216(%rsp), %xmm6
        subsd   136(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   328(%rsp), %xmm5
        movsd   %xmm5, 24(%r9)

        /* component 4 */
        movsd   184(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   264(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   224(%rsp), %xmm6
        subsd   144(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   328(%rsp), %xmm5
        movsd   %xmm5, 32(%r9)
        jmp     .Lnext

        /* ---- F <- F_L ---- */
.LcopyFL:
        movsd   152(%rsp), %xmm1
        movsd   %xmm1, 0(%r9)
        movsd   160(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)
        movsd   168(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)
        movsd   176(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)
        movsd   184(%rsp), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ---- F <- F_R ---- */
.LcopyFR:
        movsd   232(%rsp), %xmm1
        movsd   %xmm1, 0(%r9)
        movsd   240(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)
        movsd   248(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)
        movsd   256(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)
        movsd   264(%rsp), %xmm1
        movsd   %xmm1, 32(%r9)
        jmp     .Lnext

        /* ---- degenerate input: zero flux ---- */
.Lzero:
        movsd   %xmm0, 0(%r9)
        movsd   %xmm0, 8(%r9)
        movsd   %xmm0, 16(%r9)
        movsd   %xmm0, 24(%r9)
        movsd   %xmm0, 32(%r9)

        /* ---- next face ---- */
.Lnext:
        addq    $56, %rsi               /* next L state (qp) */
        addq    $56, %rdx               /* next R state (qm) */
        addq    $8, %rax                /* next shock pair   */
        addq    $40, %r9                /* next face flux    */
        decq    %r10
        jnz     .Lface

        addq    $384, %rsp
        ret
        .size   spark_riemann, .-spark_riemann

        .section        .note.GNU-stack,"",@progbits
