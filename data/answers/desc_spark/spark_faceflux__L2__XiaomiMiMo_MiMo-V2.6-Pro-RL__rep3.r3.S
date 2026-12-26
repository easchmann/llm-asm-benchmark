/* spark_faceflux -- x86-64 (System V AMD64 ABI), SSE2 only, no calls.

   void spark_faceflux(long n, const double *q, const long *shock,
                       long hybrid, double tiny, double smalldens,
                       double smallpres, double cvisc, double *flux);

   q    : cells -4..n+3, 7 doubles/cell (rho,u,v,w,p,gamma,eps);
          cell i is at q + 56*(i+4).
   shock: shock[i+1] == 0/1 marks cell i (i = -1..n).
   flux : flux[5*f + v] = component v of the flux at face f (0..n).
*/

/* ---------------------- stack frame layout ---------------------- */
        .equ    O_FLUX,    0x000   /* saved flux pointer            */
        .equ    O_HYB,     0x008   /* saved hybrid flag             */
        .equ    O_TINY,    0x010
        .equ    O_SD,      0x018   /* smalldens                     */
        .equ    O_SP,      0x020   /* smallpres                     */
        .equ    O_CV,      0x028   /* cvisc                         */
        .equ    O_D1,      0x030   /* 0.85 - 0.75                   */
        .equ    O_D2,      0x038   /* 0.75 - 0.25                   */
        .equ    O_H,       0x048   /* shock flag OR result          */

        .equ    O_T0,      0x050   /* f-tilde_j                     */
        .equ    O_T1,      0x058
        .equ    O_T2,      0x060
        .equ    O_T3,      0x068
        .equ    O_FA,      0x070   /* f_{f-1}                       */
        .equ    O_FB,      0x078   /* f_{f}                         */
        .equ    O_SCR,     0x080   /* scratch for unused q+/q-      */

        .equ    O_L0,      0x100   /* Q+ of cell A = f-1            */
        .equ    O_L1,      0x108
        .equ    O_L2,      0x110
        .equ    O_L3,      0x118
        .equ    O_L4,      0x120
        .equ    O_L5,      0x128
        .equ    O_L6,      0x130

        .equ    O_R0,      0x1C0   /* Q- of cell B = f              */
        .equ    O_R1,      0x1C8
        .equ    O_R2,      0x1D0
        .equ    O_R3,      0x1D8
        .equ    O_R4,      0x1E0
        .equ    O_R5,      0x1E8
        .equ    O_R6,      0x1F0

        .equ    O_EL,      0x200
        .equ    O_ER,      0x208
        .equ    O_SL,      0x210
        .equ    O_SR,      0x218
        .equ    O_NL,      0x220
        .equ    O_NR,      0x228
        .equ    O_DL,      0x230
        .equ    O_DR,      0x238
        .equ    O_QS,      0x240
        .equ    O_PS,      0x248

        .equ    O_U0L,     0x250
        .equ    O_U1L,     0x258
        .equ    O_U2L,     0x260
        .equ    O_U3L,     0x268
        .equ    O_U4L,     0x270

        .equ    O_F0L,     0x278
        .equ    O_F1L,     0x280
        .equ    O_F2L,     0x288
        .equ    O_F3L,     0x290
        .equ    O_F4L,     0x298

        .equ    O_U0R,     0x2A0
        .equ    O_U1R,     0x2A8
        .equ    O_U2R,     0x2B0
        .equ    O_U3R,     0x2B8
        .equ    O_U4R,     0x2C0

        .equ    O_F0R,     0x2C8
        .equ    O_F1R,     0x2D0
        .equ    O_F2R,     0x2D8
        .equ    O_F3R,     0x2E0
        .equ    O_F4R,     0x2E8

        .equ    O_S0L,     0x2F0
        .equ    O_S1L,     0x2F8
        .equ    O_S2L,     0x300
        .equ    O_S3L,     0x308
        .equ    O_S4L,     0x310

        .equ    O_S0R,     0x318
        .equ    O_S1R,     0x320
        .equ    O_S2R,     0x328
        .equ    O_S3R,     0x330
        .equ    O_S4R,     0x338

        .equ    O_O0,      0x340   /* 5 selected flux slots          */
        .equ    O_W0A,     0x368
        .equ    O_W0B,     0x390

        .equ    FRAME,     0x400

/* ----------------------------- macros -----------------------------
   All macro operands are bare frame offsets; the macros add "%rsp".
*/

/* FLATJ: %r11 = base address of cell j ; stores f-tilde_j */
        .macro  FLATJ slot
        movsd   -80(%r11), %xmm0                /* p_{j-2} */
        movsd   -24(%r11), %xmm1                /* p_{j-1} */
        movsd   32(%r11), %xmm2                 /* p_j     */
        movsd   88(%r11), %xmm3                 /* p_{j+1} */
        movsd   144(%r11), %xmm4                /* p_{j+2} */

        movsd   %xmm3, %xmm5
        subsd   %xmm1, %xmm5                    /* p_{j+1} - p_{j-1} */
        andpd   LC_pabs(%rip), %xmm5            /* Dp_j              */
        subsd   %xmm0, %xmm4
        andpd   LC_pabs(%rip), %xmm4            /* |p_{j+2}-p_{j-2}| */
        maxsd   LC_eta(%rip), %xmm4
        movsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6                    /* b_j               */
        movsd   40(%r11), %xmm7                 /* gamma_j           */
        mulsd   %xmm2, %xmm7                    /* gamma_j * p_j     */
        movsd   %xmm5, %xmm8
        divsd   %xmm7, %xmm8                    /* Z_j               */

        movsd   LC_085(%rip), %xmm9
        subsd   %xmm6, %xmm9
        divsd   O_D1(%rsp), %xmm9               /* (0.85-b)/(0.85-0.75) */
        minsd   LC_one(%rip), %xmm9
        maxsd   LC_zero(%rip), %xmm9            /* a_j               */

        movsd   LC_075(%rip), %xmm10
        subsd   %xmm8, %xmm10
        divsd   O_D2(%rsp), %xmm10              /* (0.75-Z)/(0.75-0.25) */
        minsd   LC_one(%rip), %xmm10

        movsd   64(%r11), %xmm11                /* u_{j+1} */
        ucomisd -48(%r11), %xmm11               /* u_{j+1} ? u_{j-1} */
        jae     1f
        maxsd   %xmm9, %xmm10
        jmp     2f
1:      movsd   LC_one(%rip), %xmm10
2:      movsd   %xmm10, \slot(%rsp)
        .endm

/* WENOV: %r11 = address of q_0 of this variable ; one WENO5 q+/q- */
        .macro  WENOV fac, outp, outm
        movsd   -112(%r11), %xmm0               /* q_{-2} */
        movsd   -56(%r11), %xmm1                /* q_{-1} */
        movsd   0(%r11), %xmm2                  /* q_0    */
        movsd   56(%r11), %xmm3                 /* q_{+1} */
        movsd   112(%r11), %xmm4                /* q_{+2} */

        /* ---- beta1 = 13/12 (q-2 - 2 q-1 + q0)^2 + 1/4 (q-2 - 4 q-1 + 3 q0)^2 ---- */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5                    /* 2 q_{-1} */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6                    /* (q-2 - 2q-1 + q0)^2 */

        movsd   LC_four(%rip), %xmm5
        mulsd   %xmm1, %xmm5                    /* 4 q_{-1} */
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   LC_three(%rip), %xmm5
        mulsd   %xmm2, %xmm5                    /* 3 q_0 */
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7                    /* (q-2 - 4q-1 + 3q0)^2 */

        movsd   %xmm6, %xmm8
        mulsd   LC_1312(%rip), %xmm8
        movsd   %xmm7, %xmm5
        mulsd   LC_q14(%rip), %xmm5
        addsd   %xmm5, %xmm8                    /* beta1 */

        /* ---- beta2 = 13/12 (q-1 - 2 q0 + q1)^2 + 1/4 (q-1 - q1)^2 ---- */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5                    /* 2 q_0 */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6

        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5

        movsd   %xmm6, %xmm7
        mulsd   LC_1312(%rip), %xmm7
        movsd   %xmm5, %xmm6
        mulsd   LC_q14(%rip), %xmm6
        addsd   %xmm6, %xmm7                    /* beta2 */

        /* ---- beta3 = 13/12 (q0 - 2 q1 + q2)^2 + 1/4 (3 q0 - 4 q1 + q2)^2 ---- */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5                    /* 2 q_1 */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6

        movsd   LC_three(%rip), %xmm5
        mulsd   %xmm2, %xmm5                    /* 3 q_0 */
        movsd   LC_four(%rip), %xmm9
        mulsd   %xmm3, %xmm9                    /* 4 q_1 */
        subsd   %xmm9, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5

        movsd   %xmm6, %xmm9
        mulsd   LC_1312(%rip), %xmm9
        movsd   %xmm5, %xmm6
        mulsd   LC_q14(%rip), %xmm6
        addsd   %xmm6, %xmm9                    /* beta3 */

        /* ---- tau5 = |beta1 - beta3| ---- */
        movsd   %xmm8, %xmm10
        subsd   %xmm9, %xmm10
        andpd   LC_pabs(%rip), %xmm10

        /* ---- plus weights ---- */
        movsd   %xmm8, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gp1(%rip), %xmm6
        movsd   %xmm6, %xmm11                   /* alpha1+ */

        movsd   %xmm7, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gp2(%rip), %xmm6
        movsd   %xmm6, %xmm12                   /* alpha2+ */

        movsd   %xmm9, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gp3(%rip), %xmm6
        movsd   %xmm6, %xmm13                   /* alpha3+ */

        movsd   %xmm11, %xmm5
        addsd   %xmm12, %xmm5
        addsd   %xmm13, %xmm5
        divsd   %xmm5, %xmm11
        divsd   %xmm5, %xmm12
        divsd   %xmm5, %xmm13                   /* omega+_k */

        /* ---- minus weights ---- */
        movsd   %xmm8, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gm1(%rip), %xmm6
        movsd   %xmm6, %xmm8                    /* alpha1- */

        movsd   %xmm7, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gm2(%rip), %xmm6
        movsd   %xmm6, %xmm7                    /* alpha2- */

        movsd   %xmm9, %xmm5
        addsd   LC_eps(%rip), %xmm5
        movsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm6
        addsd   LC_one(%rip), %xmm6
        mulsd   LC_gm3(%rip), %xmm6
        movsd   %xmm6, %xmm9                    /* alpha3- */

        movsd   %xmm8, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm9, %xmm5
        divsd   %xmm5, %xmm8
        divsd   %xmm5, %xmm7
        divsd   %xmm5, %xmm9                    /* omega-_k */

        /* ---- plus polynomial sum ---- */
        movsd   LC_13(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   LC_76(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   LC_116(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5                    /* P1 */
        movsd   %xmm5, %xmm14
        mulsd   %xmm11, %xmm14

        movsd   LC_m16(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   LC_56(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   LC_13(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5                    /* P2 */
        mulsd   %xmm12, %xmm5
        addsd   %xmm5, %xmm14

        movsd   LC_13(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   LC_56(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   LC_m16(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5                    /* P3 */
        mulsd   %xmm13, %xmm5
        addsd   %xmm5, %xmm14                   /* sum omega+ P */

        /* ---- minus polynomial sum ---- */
        movsd   LC_m16(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   LC_56(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm5
        movsd   LC_13(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5                    /* M1 */
        movsd   %xmm5, %xmm15
        mulsd   %xmm8, %xmm15

        movsd   LC_13(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   LC_56(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   LC_m16(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5                    /* M2 */
        mulsd   %xmm7, %xmm5
        addsd   %xmm5, %xmm15

        movsd   LC_116(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   LC_76(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   LC_13(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5                    /* M3 */
        mulsd   %xmm9, %xmm5
        addsd   %xmm5, %xmm15                   /* sum omega- M */

        /* ---- combine with the flattening factor ---- */
        movsd   \fac(%rsp), %xmm5
        movsd   %xmm5, %xmm6
        mulsd   %xmm14, %xmm6                   /* f * sum+ */
        movsd   LC_one(%rip), %xmm10
        subsd   %xmm5, %xmm10
        mulsd   %xmm2, %xmm10                   /* (1-f) * q0 */
        addsd   %xmm10, %xmm6                   /* q+ */

        movsd   \fac(%rsp), %xmm5
        mulsd   %xmm15, %xmm5                   /* f * sum- */
        addsd   %xmm10, %xmm5                   /* q- */

        /* ---- monotonicity fix-up: if (q+-q0)(q0-q-) <= 0 -> q0 ---- */
        movsd   %xmm6, %xmm11
        subsd   %xmm2, %xmm11
        movsd   %xmm2, %xmm12
        subsd   %xmm5, %xmm12
        mulsd   %xmm12, %xmm11
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm11
        ja      1f
        movsd   %xmm2, %xmm6
        movsd   %xmm2, %xmm5
1:      movsd   %xmm6, \outp(%rsp)
        movsd   %xmm5, \outm(%rsp)
        .endm

/* ============================== code ============================== */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, %r14                      /* n     */
        movq    %rsi, %r15                      /* q     */
        movq    %rdx, %r12                      /* shock */
        movq    %rcx, O_HYB(%rsp)               /* hybrid */
        movq    %r8,  O_FLUX(%rsp)              /* flux   */
        movsd   %xmm0, O_TINY(%rsp)
        movsd   %xmm1, O_SD(%rsp)
        movsd   %xmm2, O_SP(%rsp)
        movsd   %xmm3, O_CV(%rsp)

        /* flattening denominators */
        movsd   LC_085(%rip), %xmm0
        subsd   LC_075(%rip), %xmm0
        movsd   %xmm0, O_D1(%rsp)               /* 0.85 - 0.75 */
        movsd   LC_075(%rip), %xmm0
        subsd   LC_025(%rip), %xmm0
        movsd   %xmm0, O_D2(%rsp)               /* 0.75 - 0.25 */

        xorl    %ebx, %ebx                      /* f = 0 */
        leaq    224(%r15), %rbp                 /* &cell f  (q + 56*(f+4)) */
        movq    O_FLUX(%rsp), %r13              /* &flux[5f] */

/* --------------------------- face loop --------------------------- */
.Lface:
        /* ------------------------ flattening ------------------------ */
        leaq    -112(%rbp), %r11
        FLATJ   O_T0                            /* cell f-2 */
        leaq    -56(%rbp), %r11
        FLATJ   O_T1                            /* cell f-1 */
        movq    %rbp, %r11
        FLATJ   O_T2                            /* cell f   */
        leaq    56(%rbp), %r11
        FLATJ   O_T3                            /* cell f+1 */

        movsd   O_T0(%rsp), %xmm0
        minsd   O_T1(%rsp), %xmm0
        minsd   O_T2(%rsp), %xmm0
        movsd   %xmm0, O_FA(%rsp)               /* f_{f-1} */

        movsd   O_T1(%rsp), %xmm0
        minsd   O_T2(%rsp), %xmm0
        minsd   O_T3(%rsp), %xmm0
        movsd   %xmm0, O_FB(%rsp)               /* f_f     */

        /* ------------- reconstruction of cell A = f-1 (q+) ------------- */
        leaq    -56(%rbp), %r11
        WENOV   O_FA, O_L0, O_SCR
        leaq    -48(%rbp), %r11
        WENOV   O_FA, O_L1, O_SCR
        leaq    -40(%rbp), %r11
        WENOV   O_FA, O_L2, O_SCR
        leaq    -32(%rbp), %r11
        WENOV   O_FA, O_L3, O_SCR
        leaq    -24(%rbp), %r11
        WENOV   O_FA, O_L4, O_SCR
        leaq    -16(%rbp), %r11
        WENOV   O_FA, O_L5, O_SCR
        leaq    -8(%rbp), %r11
        WENOV   O_FA, O_L6, O_SCR

        /* ------------- reconstruction of cell B = f (q-) ------------- */
        movq    %rbp, %r11
        WENOV   O_FB, O_SCR, O_R0
        leaq    8(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R1
        leaq    16(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R2
        leaq    24(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R3
        leaq    32(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R4
        leaq    40(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R5
        leaq    48(%rbp), %r11
        WENOV   O_FB, O_SCR, O_R6

        /* ------------------- density / pressure floors ------------------- */
        movsd   O_L0(%rsp), %xmm0
        maxsd   O_SD(%rsp), %xmm0
        movsd   %xmm0, O_L0(%rsp)
        movsd   O_L4(%rsp), %xmm0
        maxsd   O_SP(%rsp), %xmm0
        movsd   %xmm0, O_L4(%rsp)
        movsd   O_R0(%rsp), %xmm0
        maxsd   O_SD(%rsp), %xmm0
        movsd   %xmm0, O_R0(%rsp)
        movsd   O_R4(%rsp), %xmm0
        maxsd   O_SP(%rsp), %xmm0
        movsd   %xmm0, O_R4(%rsp)

        /* ---------------------- shock flag ---------------------- */
        movq    (%r12), %rax
        orq     8(%r12), %rax
        movq    %rax, O_H(%rsp)

        /* --------------------- degeneracy test --------------------- */
        xorpd   %xmm7, %xmm7
        movsd   O_L0(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     1f
        ucomisd O_TINY(%rsp), %xmm0
        jb      .Lzero_flux
1:      movsd   O_L4(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     2f
        ucomisd O_TINY(%rsp), %xmm0
        jb      .Lzero_flux
2:      movsd   O_R0(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     3f
        ucomisd O_TINY(%rsp), %xmm0
        jb      .Lzero_flux
3:      movsd   O_R4(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     4f
        ucomisd O_TINY(%rsp), %xmm0
        jb      .Lzero_flux
4:
        /* ------------------- sound speeds, wave speeds ------------------- */
        movsd   O_L5(%rsp), %xmm0
        mulsd   O_L4(%rsp), %xmm0
        divsd   O_L0(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, %xmm15                   /* cL */
        movsd   O_R5(%rsp), %xmm1
        mulsd   O_R4(%rsp), %xmm1
        divsd   O_R0(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, %xmm14                   /* cR */

        movsd   O_L1(%rsp), %xmm2
        subsd   %xmm15, %xmm2                   /* uL - cL */
        movsd   O_R1(%rsp), %xmm3
        subsd   %xmm14, %xmm3                   /* uR - cR */
        movsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, O_SL(%rsp)               /* S_L */

        movsd   O_L1(%rsp), %xmm2
        addsd   %xmm15, %xmm2                   /* uL + cL */
        movsd   O_R1(%rsp), %xmm3
        addsd   %xmm14, %xmm3                   /* uR + cR */
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, O_SR(%rsp)               /* S_R */

        /* ------------------- energies E_L, E_R ------------------- */
        movsd   O_L1(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   O_L2(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   O_L3(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   O_L0(%rsp), %xmm0
        mulsd   LC_half(%rip), %xmm0
        addsd   O_L6(%rsp), %xmm0
        movsd   %xmm0, O_EL(%rsp)

        movsd   O_R1(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   O_R2(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   O_R3(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   O_R0(%rsp), %xmm0
        mulsd   LC_half(%rip), %xmm0
        addsd   O_R6(%rsp), %xmm0
        movsd   %xmm0, O_ER(%rsp)

        /* ---------------------- U_L , F_L ---------------------- */
        movsd   O_L0(%rsp), %xmm0
        movsd   %xmm0, O_U0L(%rsp)

        movsd   O_L1(%rsp), %xmm1
        mulsd   %xmm1, %xmm0                    /* rhoL * uL */
        movsd   %xmm0, O_U1L(%rsp)
        movsd   %xmm0, O_F0L(%rsp)

        movsd   O_L2(%rsp), %xmm1
        mulsd   O_L0(%rsp), %xmm1
        movsd   %xmm1, O_U2L(%rsp)

        movsd   O_L3(%rsp), %xmm1
        mulsd   O_L0(%rsp), %xmm1
        movsd   %xmm1, O_U3L(%rsp)

        movsd   O_EL(%rsp), %xmm1
        movsd   %xmm1, O_U4L(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   O_L1(%rsp), %xmm1
        addsd   O_L4(%rsp), %xmm1
        movsd   %xmm1, O_F1L(%rsp)              /* rho u u + p */

        movsd   %xmm0, %xmm1
        mulsd   O_L2(%rsp), %xmm1
        movsd   %xmm1, O_F2L(%rsp)              /* rho u v */

        movsd   %xmm0, %xmm1
        mulsd   O_L3(%rsp), %xmm1
        movsd   %xmm1, O_F3L(%rsp)              /* rho u w */

        movsd   O_EL(%rsp), %xmm1
        addsd   O_L4(%rsp), %xmm1
        mulsd   O_L1(%rsp), %xmm1
        movsd   %xmm1, O_F4L(%rsp)              /* (E + p) u */

        /* ---------------------- U_R , F_R ---------------------- */
        movsd   O_R0(%rsp), %xmm0
        movsd   %xmm0, O_U0R(%rsp)

        movsd   O_R1(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, O_U1R(%rsp)
        movsd   %xmm0, O_F0R(%rsp)

        movsd   O_R2(%rsp), %xmm1
        mulsd   O_R0(%rsp), %xmm1
        movsd   %xmm1, O_U2R(%rsp)

        movsd   O_R3(%rsp), %xmm1
        mulsd   O_R0(%rsp), %xmm1
        movsd   %xmm1, O_U3R(%rsp)

        movsd   O_ER(%rsp), %xmm1
        movsd   %xmm1, O_U4R(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   O_R1(%rsp), %xmm1
        addsd   O_R4(%rsp), %xmm1
        movsd   %xmm1, O_F1R(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   O_R2(%rsp), %xmm1
        movsd   %xmm1, O_F2R(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   O_R3(%rsp), %xmm1
        movsd   %xmm1, O_F3R(%rsp)

        movsd   O_ER(%rsp), %xmm1
        addsd   O_R4(%rsp), %xmm1
        mulsd   O_R1(%rsp), %xmm1
        movsd   %xmm1, O_F4R(%rsp)

        /* ---------------------- N_L , N_R ---------------------- */
        movsd   O_SL(%rsp), %xmm0
        subsd   O_L1(%rsp), %xmm0
        movsd   %xmm0, O_NL(%rsp)               /* S_L - uL */
        movsd   O_SR(%rsp), %xmm0
        subsd   O_R1(%rsp), %xmm0
        movsd   %xmm0, O_NR(%rsp)               /* S_R - uR */

        /* q* */
        movsd   O_U1R(%rsp), %xmm0
        mulsd   O_NR(%rsp), %xmm0
        movsd   O_U1L(%rsp), %xmm1
        mulsd   O_NL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        addsd   O_L4(%rsp), %xmm0
        subsd   O_R4(%rsp), %xmm0               /* numerator */
        movsd   O_R0(%rsp), %xmm1
        mulsd   O_NR(%rsp), %xmm1
        movsd   O_L0(%rsp), %xmm2
        mulsd   O_NL(%rsp), %xmm2
        subsd   %xmm2, %xmm1                    /* denominator */
        divsd   %xmm1, %xmm0
        movsd   %xmm0, O_QS(%rsp)

        /* p* */
        movsd   %xmm0, %xmm1
        subsd   O_L1(%rsp), %xmm1
        movsd   O_L0(%rsp), %xmm2
        mulsd   O_NL(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   O_L4(%rsp), %xmm2
        movsd   %xmm2, O_PS(%rsp)

        /* D_L , D_R */
        movsd   O_SL(%rsp), %xmm1
        subsd   O_QS(%rsp), %xmm1
        movsd   %xmm1, O_DL(%rsp)
        movsd   O_SR(%rsp), %xmm1
        subsd   O_QS(%rsp), %xmm1
        movsd   %xmm1, O_DR(%rsp)

        /* ------------------- flux selection ------------------- */
        movq    O_HYB(%rsp), %rax
        testq   %rax, %rax
        jnz     .Ltryhy

.Lnonhy:
        xorpd   %xmm7, %xmm7
        movsd   O_SL(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jae     .Lsel_FL                        /* S_L >= 0 */
        movsd   O_QS(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jae     .Lsel_starL                     /* q* >= 0 */
        movsd   O_SR(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jae     .Lsel_starR                     /* S_R >= 0 */
        jmp     .Lsel_FR

.Ltryhy:
        movq    O_H(%rsp), %rax
        testq   %rax, %rax
        jz      .Lnonhy
        xorpd   %xmm7, %xmm7
        movsd   O_SL(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        ja      .Lsel_FL                        /* S_L > 0 */
        movsd   O_SR(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lsel_FR                        /* S_R < 0 */
        jmp     .Lsel_HLL

/* ------------------- F = F_L ------------------- */
.Lsel_FL:
        movsd   O_F0L(%rsp), %xmm0
        movsd   %xmm0, O_O0(%rsp)
        movsd   O_F1L(%rsp), %xmm0
        movsd   %xmm0, O_O0+8(%rsp)
        movsd   O_F2L(%rsp), %xmm0
        movsd   %xmm0, O_O0+16(%rsp)
        movsd   O_F3L(%rsp), %xmm0
        movsd   %xmm0, O_O0+24(%rsp)
        movsd   O_F4L(%rsp), %xmm0
        movsd   %xmm0, O_O0+32(%rsp)
        jmp     .Lvisc

/* ------------------- F = F_R ------------------- */
.Lsel_FR:
        movsd   O_F0R(%rsp), %xmm0
        movsd   %xmm0, O_O0(%rsp)
        movsd   O_F1R(%rsp), %xmm0
        movsd   %xmm0, O_O0+8(%rsp)
        movsd   O_F2R(%rsp), %xmm0
        movsd   %xmm0, O_O0+16(%rsp)
        movsd   O_F3R(%rsp), %xmm0
        movsd   %xmm0, O_O0+24(%rsp)
        movsd   O_F4R(%rsp), %xmm0
        movsd   %xmm0, O_O0+32(%rsp)
        jmp     .Lvisc

/* ------- F = F_L + S_L (U*_L - U_L) ------- */
.Lsel_starL:
        movsd   O_L0(%rsp), %xmm0
        mulsd   O_NL(%rsp), %xmm0
        divsd   O_DL(%rsp), %xmm0
        movsd   %xmm0, O_S0L(%rsp)              /* rho N / D */

        movsd   %xmm0, %xmm1
        mulsd   O_QS(%rsp), %xmm1
        movsd   %xmm1, O_S1L(%rsp)              /* * q* */

        movsd   O_L2(%rsp), %xmm1
        mulsd   O_L0(%rsp), %xmm1
        mulsd   O_NL(%rsp), %xmm1
        divsd   O_DL(%rsp), %xmm1
        movsd   %xmm1, O_S2L(%rsp)              /* rho v N / D */

        movsd   O_L3(%rsp), %xmm1
        mulsd   O_L0(%rsp), %xmm1
        mulsd   O_NL(%rsp), %xmm1
        divsd   O_DL(%rsp), %xmm1
        movsd   %xmm1, O_S3L(%rsp)              /* rho w N / D */

        movsd   O_EL(%rsp), %xmm1
        mulsd   O_NL(%rsp), %xmm1
        movsd   O_PS(%rsp), %xmm2
        mulsd   O_QS(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   O_L4(%rsp), %xmm2
        mulsd   O_L1(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   O_DL(%rsp), %xmm1
        movsd   %xmm1, O_S4L(%rsp)

        xorl    %eax, %eax
1:      movsd   O_S0L(%rsp,%rax,8), %xmm0
        subsd   O_U0L(%rsp,%rax,8), %xmm0
        mulsd   O_SL(%rsp), %xmm0
        addsd   O_F0L(%rsp,%rax,8), %xmm0
        movsd   %xmm0, O_O0(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      1b
        jmp     .Lvisc

/* ------- F = F_R + S_R (U*_R - U_R) ------- */
.Lsel_starR:
        movsd   O_R0(%rsp), %xmm0
        mulsd   O_NR(%rsp), %xmm0
        divsd   O_DR(%rsp), %xmm0
        movsd   %xmm0, O_S0R(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   O_QS(%rsp), %xmm1
        movsd   %xmm1, O_S1R(%rsp)

        movsd   O_R2(%rsp), %xmm1
        mulsd   O_R0(%rsp), %xmm1
        mulsd   O_NR(%rsp), %xmm1
        divsd   O_DR(%rsp), %xmm1
        movsd   %xmm1, O_S2R(%rsp)

        movsd   O_R3(%rsp), %xmm1
        mulsd   O_R0(%rsp), %xmm1
        mulsd   O_NR(%rsp), %xmm1
        divsd   O_DR(%rsp), %xmm1
        movsd   %xmm1, O_S3R(%rsp)

        movsd   O_ER(%rsp), %xmm1
        mulsd   O_NR(%rsp), %xmm1
        movsd   O_PS(%rsp), %xmm2
        mulsd   O_QS(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   O_R4(%rsp), %xmm2
        mulsd   O_R1(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   O_DR(%rsp), %xmm1
        movsd   %xmm1, O_S4R(%rsp)

        xorl    %eax, %eax
1:      movsd   O_S0R(%rsp,%rax,8), %xmm0
        subsd   O_U0R(%rsp,%rax,8), %xmm0
        mulsd   O_SR(%rsp), %xmm0
        addsd   O_F0R(%rsp,%rax,8), %xmm0
        movsd   %xmm0, O_O0(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      1b
        jmp     .Lvisc

/* ------------------- hybrid HLL ------------------- */
.Lsel_HLL:
        movsd   O_SR(%rsp), %xmm2
        subsd   O_SL(%rsp), %xmm2               /* S_R - S_L */
        movsd   O_SR(%rsp), %xmm3
        mulsd   O_SL(%rsp), %xmm3               /* S_R * S_L */

        xorl    %eax, %eax
1:      movsd   O_SR(%rsp), %xmm0
        mulsd   O_F0L(%rsp,%rax,8), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_F0R(%rsp,%rax,8), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_U0R(%rsp,%rax,8), %xmm1
        subsd   O_U0L(%rsp,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm2, %xmm0
        movsd   %xmm0, O_O0(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      1b
        jmp     .Lvisc

/* ------------- degenerate state : zero Riemann flux ------------- */
.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, O_O0(%rsp)
        movsd   %xmm0, O_O0+8(%rsp)
        movsd   %xmm0, O_O0+16(%rsp)
        movsd   %xmm0, O_O0+24(%rsp)
        movsd   %xmm0, O_O0+32(%rsp)

/* ---------------- viscosicity + store ---------------- */
.Lvisc:
        /* nu = cvisc * max(u_A - u_B, 0)   (unreconstructed cells) */
        movsd   -48(%rbp), %xmm0                /* u_A (cell f-1) */
        subsd   8(%rbp), %xmm0                  /* u_A - u_B (cell f) */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   O_CV(%rsp), %xmm0               /* nu */

        /* W_A */
        movsd   -56(%rbp), %xmm1                /* rho_A */
        movsd   %xmm1, O_W0A(%rsp)
        movsd   -48(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0A+8(%rsp)
        movsd   -40(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0A+16(%rsp)
        movsd   -32(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0A+24(%rsp)
        movsd   -48(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   -40(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   LC_half(%rip), %xmm2
        addsd   -8(%rbp), %xmm2                 /* + eps_A */
        movsd   %xmm2, O_W0A+32(%rsp)

        /* W_B */
        movsd   0(%rbp), %xmm1                  /* rho_B */
        movsd   %xmm1, O_W0B(%rsp)
        movsd   8(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0B+8(%rsp)
        movsd   16(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0B+16(%rsp)
        movsd   24(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, O_W0B+24(%rsp)
        movsd   8(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   LC_half(%rip), %xmm2
        addsd   48(%rbp), %xmm2                 /* + eps_B */
        movsd   %xmm2, O_W0B+32(%rsp)

        /* out += nu * (W_A - W_B) */
        xorl    %eax, %eax
1:      movsd   O_W0A(%rsp,%rax,8), %xmm1
        subsd   O_W0B(%rsp,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   O_O0(%rsp,%rax,8), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, O_O0(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      1b

        /* store flux[5f .. 5f+4] */
        xorl    %eax, %eax
1:      movsd   O_O0(%rsp,%rax,8), %xmm0
        movsd   %xmm0, (%r13,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      1b

        /* next face */
        addq    $40, %r13
        addq    $8, %r12
        addq    $56, %rbp
        incq    %rbx
        cmpq    %r14, %rbx
        jbe     .Lface

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spark_faceflux, .-spark_faceflux

/* ------------------------- constants ------------------------- */

        .section .rodata
        .p2align 4
LC_pabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .p2align 3
LC_zero:        .double 0.0
LC_one:         .double 1.0
LC_three:       .double 3.0
LC_four:        .double 4.0
LC_half:        .double 0.5
LC_085:         .double 0.85
LC_075:         .double 0.75
LC_025:         .double 0.25
LC_eta:         .double 1e-99
LC_eps:         .double 1e-36
LC_1312:        .double 1.0833333333333333333333333333333333333333
LC_q14:         .double 0.25
LC_13:          .double 0.3333333333333333333333333333333333333333
LC_76:          .double 1.1666666666666666666666666666666666666667
LC_116:         .double 1.8333333333333333333333333333333333333333
LC_m16:         .double -0.1666666666666666666666666666666666666667
LC_56:          .double 0.8333333333333333333333333333333333333333
LC_gp1:         .double 0.1
LC_gp2:         .double 0.6
LC_gp3:         .double 0.3
LC_gm1:         .double 0.3
LC_gm2:         .double 0.6
LC_gm3:         .double 0.1

        .section .note.GNU-stack,"",@progbits
