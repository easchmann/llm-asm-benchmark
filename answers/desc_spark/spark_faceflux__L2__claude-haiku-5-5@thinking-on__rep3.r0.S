/*
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * x86-64 SysV, GNU as, AT&T syntax. Scalar SSE2 only, no calls.
 * Stack frame: fixed 1088-byte area addressed rbp-relative.
 */

        .text

/* ---- frame slots (rbp-relative) ---- */
        .equ S_N,    -48
        .equ S_Q,    -56
        .equ S_SH,   -64
        .equ S_FL,   -72
        .equ S_HY,   -80
        .equ S_TINY, -88
        .equ S_SD,   -96
        .equ S_SP,  -104
        .equ S_CV,  -112
        .equ S_F,   -120        /* face index f */
        .equ S_T,   -128        /* t: 0 -> cell f-1, 1 -> cell f */
        .equ S_C,   -136        /* cell C */
        .equ S_FC,  -144        /* flattening factor f_C */
        .equ L_BUF, -264        /* left state  [7] : rho,u,v,w,p,g,eps */
        .equ R_BUF, -200        /* right state [7] */
        .equ S_PC,  -280        /* &q[C][0] */
        .equ S_VV,  -288        /* variable index */
        .equ S_OUT, -296        /* output buffer for current t */
        .equ S_HF,  -304        /* H flag (nonzero = shock) */
        .equ S_QPR, -312        /* q+ raw */
        .equ S_NU,  -320        /* viscosity coefficient nu */
        .equ S_SL,  -328
        .equ S_SR,  -336
        .equ S_CL,  -344
        .equ S_CR,  -352
        .equ S_QS,  -360        /* q* */
        .equ S_PS,  -368        /* p* */
        .equ S_NL,  -376
        .equ S_NR,  -384
        .equ S_DL,  -392
        .equ S_DR,  -400
        .equ S_EL,  -408
        .equ S_ER,  -416
        .equ A_FL,  -464        /* F_L[5]  (also reused for W_A) */
        .equ A_FR,  -504        /* F_R[5]  (also reused for W_B) */
        .equ A_UL,  -544        /* U_L[5] */
        .equ A_UR,  -584        /* U_R[5] */
        .equ A_USL, -624        /* U*_L[5] */
        .equ A_USR, -664        /* U*_R[5] */
        .equ A_RES, -704        /* F^R[5] */

/* ---- macros ---- */

/* f~_j for j = C + K, where rdx = &q[C][0], \D = 56*K */
        .macro FTIL D
        movsd   (\D+88)(%rdx), %xmm0       /* p_{j+1} */
        subsd   (\D-24)(%rdx), %xmm0       /* - p_{j-1} */
        movq    %xmm0, %rax
        btrq    $63, %rax
        movq    %rax, %xmm0                /* dp = |p_{j+1}-p_{j-1}| */
        movsd   (\D+144)(%rdx), %xmm1      /* p_{j+2} */
        subsd   (\D-80)(%rdx), %xmm1       /* - p_{j-2} */
        movq    %xmm1, %rax
        btrq    $63, %rax
        movq    %rax, %xmm1
        movsd   c_eta(%rip), %xmm2
        maxsd   %xmm1, %xmm2               /* den = max(eta, |..|) */
        movapd  %xmm0, %xmm1
        divsd   %xmm2, %xmm1               /* b = dp/den */
        movsd   (\D+40)(%rdx), %xmm3      /* gamma_j */
        mulsd   (\D+32)(%rdx), %xmm3      /* gamma_j p_j */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4               /* Z = dp/(gamma p) */
        movsd   c_085(%rip), %xmm5
        subsd   %xmm1, %xmm5               /* 0.85 - b */
        divsd   c_s01(%rip), %xmm5
        movsd   c_one(%rip), %xmm7
        minsd   %xmm7, %xmm5
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm5               /* a */
        movsd   c_075(%rip), %xmm6
        subsd   %xmm4, %xmm6               /* 0.75 - Z */
        divsd   c_05(%rip), %xmm6
        movsd   c_one(%rip), %xmm7
        minsd   %xmm7, %xmm6
        maxsd   %xmm5, %xmm6               /* g = max(a, min(1,..)) */
        movsd   (\D+64)(%rdx), %xmm7       /* u_{j+1} */
        ucomisd (\D-48)(%rdx), %xmm7       /* vs u_{j-1} */
        jb      5f
        movsd   c_one(%rip), %xmm6         /* else 1 */
5:
        .endm

/* if (0 < x < tiny) -> zero flux. x is in slot \mm */
        .macro TINYCHK mm
        movsd   \mm(%rbp), %xmm0
        ucomisd c_zero(%rip), %xmm0
        jbe     2f
        ucomisd S_TINY(%rbp), %xmm0
        jb      zero_flux
2:
        .endm

/* Conservative and flux state.
 * rh,uu,vv,ww,pp,ee: slots of rho,u,v,w,p,eps. es: slot for E.
 * ub: U[5] base, fb: F[5] base. */
        .macro STATE rh, uu, vv, ww, pp, ee, es, ub, fb
        movsd   \uu(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   \vv(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   \ww(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0               /* |u|^2 */
        mulsd   \rh(%rbp), %xmm0
        mulsd   c_half(%rip), %xmm0
        addsd   \ee(%rbp), %xmm0           /* E */
        movsd   %xmm0, \es(%rbp)
        movsd   \rh(%rbp), %xmm2           /* rho */
        movsd   \uu(%rbp), %xmm3           /* u */
        movsd   \vv(%rbp), %xmm4           /* v */
        movsd   \ww(%rbp), %xmm5           /* w */
        movsd   \pp(%rbp), %xmm6           /* p */
        movapd  %xmm2, %xmm7
        mulsd   %xmm3, %xmm7               /* rho u */
        movsd   %xmm2, \ub(%rbp)
        movsd   %xmm7, \ub+8(%rbp)
        movapd  %xmm2, %xmm8
        mulsd   %xmm4, %xmm8               /* rho v */
        movsd   %xmm8, \ub+16(%rbp)
        movapd  %xmm2, %xmm9
        mulsd   %xmm5, %xmm9               /* rho w */
        movsd   %xmm9, \ub+24(%rbp)
        movsd   %xmm0, \ub+32(%rbp)        /* E */
        movsd   %xmm7, \fb(%rbp)           /* rho u */
        movapd  %xmm7, %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm6, %xmm10
        movsd   %xmm10, \fb+8(%rbp)        /* rho u^2 + p */
        movapd  %xmm7, %xmm10
        mulsd   %xmm4, %xmm10
        movsd   %xmm10, \fb+16(%rbp)       /* rho u v */
        movapd  %xmm7, %xmm10
        mulsd   %xmm5, %xmm10
        movsd   %xmm10, \fb+24(%rbp)       /* rho u w */
        movsd   \es(%rbp), %xmm10
        addsd   %xmm6, %xmm10
        mulsd   %xmm3, %xmm10              /* (E+p) u */
        movsd   %xmm10, \fb+32(%rbp)
        .endm

/* Star state. D = S - q*, U*[0..4] written to ub. */
        .macro USTAR rh, uu, vv, ww, pp, es, ns, ss, ds, ub
        movsd   \ss(%rbp), %xmm0
        subsd   S_QS(%rbp), %xmm0          /* D = S - q* */
        movsd   %xmm0, \ds(%rbp)
        movsd   \ns(%rbp), %xmm1           /* N */
        movsd   \rh(%rbp), %xmm2
        mulsd   %xmm1, %xmm2               /* rho N */
        divsd   %xmm0, %xmm2               /* m = rho N / D */
        movsd   %xmm2, \ub(%rbp)
        movapd  %xmm2, %xmm3
        mulsd   S_QS(%rbp), %xmm3
        movsd   %xmm3, \ub+8(%rbp)         /* m q* */
        movsd   \vv(%rbp), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, \ub+16(%rbp)       /* m v */
        movsd   \ww(%rbp), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, \ub+24(%rbp)       /* m w */
        movsd   \es(%rbp), %xmm5
        mulsd   \ns(%rbp), %xmm5           /* E N */
        movsd   S_PS(%rbp), %xmm6
        mulsd   S_QS(%rbp), %xmm6          /* p* q* */
        addsd   %xmm6, %xmm5
        movsd   \pp(%rbp), %xmm6
        mulsd   \uu(%rbp), %xmm6           /* p u */
        subsd   %xmm6, %xmm5
        divsd   %xmm0, %xmm5               /* / D */
        movsd   %xmm5, \ub+32(%rbp)
        .endm

/* F^R = F + S*(U* - U) for 5 components. Uses xmm7 = S. */
        .macro M_COMB fb, ub, usb, ss
        movsd   \ss(%rbp), %xmm7
        movq    $0, %rcx
1:
        movsd   \usb(%rbp,%rcx,8), %xmm0
        subsd   \ub(%rbp,%rcx,8), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   \fb(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, A_RES(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      1b
        .endm

/* F^R = F_L (copy) */
        .macro M_COPY src
        movq    $0, %rcx
1:
        movsd   \src(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, A_RES(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      1b
        .endm

/* HLL flux */
        .macro M_HLL
        movsd   S_SR(%rbp), %xmm7          /* S_R */
        movsd   S_SL(%rbp), %xmm6          /* S_L */
        movsd   S_SR(%rbp), %xmm4
        subsd   S_SL(%rbp), %xmm4          /* S_R - S_L */
        movsd   S_SR(%rbp), %xmm5
        mulsd   S_SL(%rbp), %xmm5          /* S_R S_L */
        movq    $0, %rcx
1:
        movsd   A_FL(%rbp,%rcx,8), %xmm0
        mulsd   %xmm7, %xmm0               /* S_R F_L */
        movsd   A_FR(%rbp,%rcx,8), %xmm1
        mulsd   %xmm6, %xmm1               /* S_L F_R */
        subsd   %xmm1, %xmm0
        movsd   A_UR(%rbp,%rcx,8), %xmm2
        subsd   A_UL(%rbp,%rcx,8), %xmm2   /* U_R - U_L */
        mulsd   %xmm5, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, A_RES(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      1b
        .endm

/* Conservative write of W_C = (rho, rho u, rho v, rho w, E^v) for cell at base reg */
        .macro WCELL base, dst
        movsd   0(\base), %xmm0            /* rho */
        movsd   8(\base), %xmm1            /* u */
        movsd   16(\base), %xmm2           /* v */
        movsd   24(\base), %xmm3           /* w */
        movsd   48(\base), %xmm4           /* eps */
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   c_half(%rip), %xmm5
        addsd   %xmm4, %xmm5               /* E^v */
        movsd   %xmm0, \dst(%rbp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \dst+8(%rbp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \dst+16(%rbp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \dst+24(%rbp)
        movsd   %xmm5, \dst+32(%rbp)
        .endm

/* ---- entry ---- */
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1088, %rsp

        movq    %rdi, S_N(%rbp)
        movq    %rsi, S_Q(%rbp)
        movq    %rdx, S_SH(%rbp)
        movq    %rcx, S_HY(%rbp)
        movq    %r8,  S_FL(%rbp)
        movsd   %xmm0, S_TINY(%rbp)
        movsd   %xmm1, S_SD(%rbp)
        movsd   %xmm2, S_SP(%rbp)
        movsd   %xmm3, S_CV(%rbp)

        movq    $0, S_F(%rbp)

/* ================= face loop ================= */
face_loop:
        movq    S_F(%rbp), %rax
        cmpq    S_N(%rbp), %rax
        jg      all_done
        movq    %rax, %rbx
        imulq   $40, %rbx, %rbx
        addq    S_FL(%rbp), %rbx           /* rbx = flux + 5*f */

        movq    $0, S_T(%rbp)

/* ---- build left/right states for t=0 (cell f-1) and t=1 (cell f) ---- */
t_loop:
        movq    S_F(%rbp), %rax
        addq    S_T(%rbp), %rax
        subq    $1, %rax                   /* C = f - 1 + t */
        movq    %rax, S_C(%rbp)
        leaq    4(%rax), %rdx
        imulq   $56, %rdx, %rdx
        addq    S_Q(%rbp), %rdx            /* rdx = &q[C][0] */
        movq    %rdx, S_PC(%rbp)
        movq    S_T(%rbp), %rax
        shlq    $6, %rax
        leaq    L_BUF(%rbp,%rax), %rcx     /* out = L_BUF + 64 t */
        movq    %rcx, S_OUT(%rbp)

        /* flattening: f_C = min over j=C-1,C,C+1 of f~_j */
        movsd   c_one(%rip), %xmm9
        FTIL    -56
        minsd   %xmm6, %xmm9
        FTIL    0
        minsd   %xmm6, %xmm9
        FTIL    56
        minsd   %xmm6, %xmm9
        movsd   %xmm9, S_FC(%rbp)

        movq    $0, S_VV(%rbp)
recon_v:
        movq    S_PC(%rbp), %rsi
        movq    S_VV(%rbp), %rax
        leaq    (%rsi,%rax,8), %rsi        /* &q[C][v] */
        movsd   -112(%rsi), %xmm0          /* qm2 */
        movsd   -56(%rsi), %xmm1           /* qm1 */
        movsd   (%rsi), %xmm2              /* q0  */
        movsd   56(%rsi), %xmm3            /* qp1 */
        movsd   112(%rsi), %xmm4           /* qp2 */

        /* beta1 -> xmm8 */
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5               /* 2 qm1 */
        movapd  %xmm0, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm2, %xmm8               /* d1 */
        mulsd   %xmm8, %xmm8
        mulsd   c_13_12(%rip), %xmm8
        movapd  %xmm1, %xmm5
        mulsd   c_four(%rip), %xmm5        /* 4 qm1 */
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm2, %xmm5
        mulsd   c_three(%rip), %xmm5       /* 3 q0 */
        addsd   %xmm5, %xmm6               /* e1 */
        mulsd   %xmm6, %xmm6
        mulsd   c_quarter(%rip), %xmm6
        addsd   %xmm6, %xmm8               /* beta1 */

        /* beta2 -> xmm9 */
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5               /* 2 q0 */
        movapd  %xmm1, %xmm9
        subsd   %xmm5, %xmm9
        addsd   %xmm3, %xmm9               /* d2 */
        mulsd   %xmm9, %xmm9
        mulsd   c_13_12(%rip), %xmm9
        movapd  %xmm1, %xmm5
        subsd   %xmm3, %xmm5               /* e2 */
        mulsd   %xmm5, %xmm5
        mulsd   c_quarter(%rip), %xmm5
        addsd   %xmm5, %xmm9               /* beta2 */

        /* beta3 -> xmm10 */
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5               /* 2 qp1 */
        movapd  %xmm2, %xmm10
        subsd   %xmm5, %xmm10
        addsd   %xmm4, %xmm10              /* d3 */
        mulsd   %xmm10, %xmm10
        mulsd   c_13_12(%rip), %xmm10
        movapd  %xmm2, %xmm6
        mulsd   c_three(%rip), %xmm6       /* 3 q0 */
        movapd  %xmm3, %xmm5
        mulsd   c_four(%rip), %xmm5        /* 4 qp1 */
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6               /* e3 */
        mulsd   %xmm6, %xmm6
        mulsd   c_quarter(%rip), %xmm6
        addsd   %xmm6, %xmm10              /* beta3 */

        /* tau5 -> xmm11 */
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        movq    %xmm11, %rax
        btrq    $63, %rax
        movq    %rax, %xmm11

        /* r_k = 1 + tau5/(beta_k + 1e-36) -> xmm12,13,14 */
        movsd   c_tiny36(%rip), %xmm15
        movapd  %xmm8, %xmm12
        addsd   %xmm15, %xmm12
        movapd  %xmm11, %xmm5
        divsd   %xmm12, %xmm5
        addsd   c_one(%rip), %xmm5
        movapd  %xmm5, %xmm12
        movapd  %xmm9, %xmm13
        addsd   %xmm15, %xmm13
        movapd  %xmm11, %xmm5
        divsd   %xmm13, %xmm5
        addsd   c_one(%rip), %xmm5
        movapd  %xmm5, %xmm13
        movapd  %xmm10, %xmm14
        addsd   %xmm15, %xmm14
        movapd  %xmm11, %xmm5
        divsd   %xmm14, %xmm5
        addsd   c_one(%rip), %xmm5
        movapd  %xmm5, %xmm14

        /* ---- plus reconstruction ---- */
        xorpd   %xmm6, %xmm6               /* Np */
        xorpd   %xmm7, %xmm7               /* Dp */
        /* P1 */
        movapd  %xmm0, %xmm5
        mulsd   c_third(%rip), %xmm5
        movapd  %xmm1, %xmm15
        mulsd   c_7_6(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movapd  %xmm2, %xmm15
        mulsd   c_11_6(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movsd   c_gp1(%rip), %xmm8
        mulsd   %xmm12, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        /* P2 */
        movapd  %xmm2, %xmm5
        mulsd   c_5_6(%rip), %xmm5
        movapd  %xmm3, %xmm15
        mulsd   c_third(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movapd  %xmm1, %xmm15
        mulsd   c_sixth(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movsd   c_gp2(%rip), %xmm8
        mulsd   %xmm13, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        /* P3 */
        movapd  %xmm2, %xmm5
        mulsd   c_third(%rip), %xmm5
        movapd  %xmm3, %xmm15
        mulsd   c_5_6(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movapd  %xmm4, %xmm15
        mulsd   c_sixth(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movsd   c_gp3(%rip), %xmm8
        mulsd   %xmm14, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        divsd   %xmm7, %xmm6
        movsd   %xmm6, S_QPR(%rbp)

        /* ---- minus reconstruction ---- */
        xorpd   %xmm6, %xmm6
        xorpd   %xmm7, %xmm7
        /* M1 */
        movapd  %xmm1, %xmm5
        mulsd   c_5_6(%rip), %xmm5
        movapd  %xmm2, %xmm15
        mulsd   c_third(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movapd  %xmm0, %xmm15
        mulsd   c_sixth(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movsd   c_gm1(%rip), %xmm8
        mulsd   %xmm12, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        /* M2 */
        movapd  %xmm1, %xmm5
        mulsd   c_third(%rip), %xmm5
        movapd  %xmm2, %xmm15
        mulsd   c_5_6(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movapd  %xmm3, %xmm15
        mulsd   c_sixth(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movsd   c_gm2(%rip), %xmm8
        mulsd   %xmm13, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        /* M3 */
        movapd  %xmm2, %xmm5
        mulsd   c_11_6(%rip), %xmm5
        movapd  %xmm3, %xmm15
        mulsd   c_7_6(%rip), %xmm15
        subsd   %xmm15, %xmm5
        movapd  %xmm4, %xmm15
        mulsd   c_third(%rip), %xmm15
        addsd   %xmm15, %xmm5
        movsd   c_gm3(%rip), %xmm8
        mulsd   %xmm14, %xmm8
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm6
        addsd   %xmm8, %xmm7
        divsd   %xmm7, %xmm6               /* q- raw */

        /* combine with flattening: f*q + (1-f)*q0 */
        movsd   S_FC(%rbp), %xmm10         /* f */
        movsd   c_one(%rip), %xmm11
        subsd   %xmm10, %xmm11             /* 1-f */
        mulsd   %xmm2, %xmm11              /* (1-f) q0 */
        mulsd   %xmm10, %xmm6
        addsd   %xmm11, %xmm6              /* qm -> xmm6 */
        movapd  %xmm6, %xmm9               /* qm */
        movsd   S_QPR(%rbp), %xmm8
        mulsd   %xmm10, %xmm8
        addsd   %xmm11, %xmm8              /* qp */

        /* if (qp - q0)(q0 - qm) <= 0 -> both = q0 */
        movapd  %xmm8, %xmm5
        subsd   %xmm2, %xmm5
        movapd  %xmm2, %xmm7
        subsd   %xmm9, %xmm7
        mulsd   %xmm7, %xmm5
        ucomisd c_zero(%rip), %xmm5
        ja      rc_keep
        movapd  %xmm2, %xmm8
        movapd  %xmm2, %xmm9
rc_keep:
        cmpq    $0, S_T(%rbp)
        je      rc_store
        movapd  %xmm9, %xmm8               /* t=1: use minus state */
rc_store:
        movq    S_OUT(%rbp), %rdi
        movq    S_VV(%rbp), %rax
        movsd   %xmm8, (%rdi,%rax,8)

        incq    S_VV(%rbp)
        cmpq    $7, S_VV(%rbp)
        jl      recon_v

        incq    S_T(%rbp)
        cmpq    $2, S_T(%rbp)
        jl      t_loop

/* ---- floors ---- */
        movsd   -264(%rbp), %xmm0          /* rhoL */
        maxsd   S_SD(%rbp), %xmm0
        movsd   %xmm0, -264(%rbp)
        movsd   -232(%rbp), %xmm0          /* pL */
        maxsd   S_SP(%rbp), %xmm0
        movsd   %xmm0, -232(%rbp)
        movsd   -200(%rbp), %xmm0          /* rhoR */
        maxsd   S_SD(%rbp), %xmm0
        movsd   %xmm0, -200(%rbp)
        movsd   -168(%rbp), %xmm0          /* pR */
        maxsd   S_SP(%rbp), %xmm0
        movsd   %xmm0, -168(%rbp)

/* ---- H = shock[f] | shock[f+1] ---- */
        movq    S_F(%rbp), %rax
        movq    S_SH(%rbp), %rcx
        movq    (%rcx,%rax,8), %rdx
        movq    8(%rcx,%rax,8), %rsi
        orq     %rsi, %rdx
        movq    %rdx, S_HF(%rbp)

/* ---- zero-flux test ---- */
        TINYCHK -264
        TINYCHK -232
        TINYCHK -200
        TINYCHK -168

/* ---- sound speeds ---- */
        movsd   -224(%rbp), %xmm0          /* gL */
        mulsd   -232(%rbp), %xmm0          /* gL pL */
        divsd   -264(%rbp), %xmm0          /* / rhoL */
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, S_CL(%rbp)
        movsd   -160(%rbp), %xmm0          /* gR */
        mulsd   -168(%rbp), %xmm0          /* gR pR */
        divsd   -200(%rbp), %xmm0          /* / rhoR */
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, S_CR(%rbp)

/* ---- wave speeds ---- */
        movsd   -256(%rbp), %xmm0          /* uL */
        subsd   S_CL(%rbp), %xmm0
        movsd   -192(%rbp), %xmm1          /* uR */
        subsd   S_CR(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, S_SL(%rbp)
        movsd   -256(%rbp), %xmm0
        addsd   S_CL(%rbp), %xmm0
        movsd   -192(%rbp), %xmm1
        addsd   S_CR(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, S_SR(%rbp)

/* ---- states U_s, F_s ---- */
        STATE   -264, -256, -248, -240, -232, -216, S_EL, A_UL, A_FL
        STATE   -200, -192, -184, -176, -168, -152, S_ER, A_UR, A_FR

/* ---- q*, p* ---- */
        movsd   S_SL(%rbp), %xmm0
        subsd   -256(%rbp), %xmm0          /* NL = SL - uL */
        movsd   %xmm0, S_NL(%rbp)
        movsd   S_SR(%rbp), %xmm1
        subsd   -192(%rbp), %xmm1          /* NR = SR - uR */
        movsd   %xmm1, S_NR(%rbp)
        movsd   -264(%rbp), %xmm2          /* rhoL */
        mulsd   %xmm0, %xmm2               /* rhoL NL */
        movapd  %xmm2, %xmm3
        mulsd   -256(%rbp), %xmm3          /* rhoL NL uL */
        movsd   -200(%rbp), %xmm4          /* rhoR */
        mulsd   %xmm1, %xmm4               /* rhoR NR */
        movapd  %xmm4, %xmm5
        mulsd   -192(%rbp), %xmm5          /* rhoR NR uR */
        movapd  %xmm5, %xmm6
        subsd   %xmm3, %xmm6
        addsd   -232(%rbp), %xmm6          /* + pL */
        subsd   -168(%rbp), %xmm6          /* - pR */
        movapd  %xmm4, %xmm7
        subsd   %xmm2, %xmm7               /* rhoR NR - rhoL NL */
        divsd   %xmm7, %xmm6
        movsd   %xmm6, S_QS(%rbp)

        movsd   S_QS(%rbp), %xmm0
        subsd   -256(%rbp), %xmm0          /* q* - uL */
        movsd   -264(%rbp), %xmm1
        mulsd   S_NL(%rbp), %xmm1          /* rhoL NL */
        mulsd   %xmm0, %xmm1
        addsd   -232(%rbp), %xmm1          /* p* */
        movsd   %xmm1, S_PS(%rbp)

        USTAR   -264, -256, -248, -240, -232, S_EL, S_NL, S_SL, S_DL, A_USL
        USTAR   -200, -192, -184, -176, -168, S_ER, S_NR, S_SR, S_DR, A_USR

/* ---- flux selection ---- */
        cmpq    $0, S_HY(%rbp)
        je      std_path
        cmpq    $0, S_HF(%rbp)
        je      std_path

        /* hybrid, shock present */
        movsd   S_SL(%rbp), %xmm0
        ucomisd c_zero(%rip), %xmm0
        ja      hyb_FL
        movsd   S_SR(%rbp), %xmm1
        ucomisd c_zero(%rip), %xmm1
        jb      hyb_FR
        M_HLL
        jmp     flux_done
hyb_FL:
        M_COPY  A_FL
        jmp     flux_done
hyb_FR:
        M_COPY  A_FR
        jmp     flux_done

std_path:
        movsd   S_SL(%rbp), %xmm0
        ucomisd c_zero(%rip), %xmm0
        jae     std_FL
        movsd   S_QS(%rbp), %xmm1
        ucomisd c_zero(%rip), %xmm1
        jae     std_starL
        movsd   S_SR(%rbp), %xmm2
        ucomisd c_zero(%rip), %xmm2
        jae     std_starR
        M_COPY  A_FR
        jmp     flux_done
std_FL:
        M_COPY  A_FL
        jmp     flux_done
std_starL:
        M_COMB  A_FL, A_UL, A_USL, S_SL
        jmp     flux_done
std_starR:
        M_COMB  A_FR, A_UR, A_USR, S_SR

flux_done:
        jmp     visc

/* ---- zero Riemann flux ---- */
zero_flux:
        xorpd   %xmm0, %xmm0
        movq    $0, %rcx
zf_loop:
        movsd   %xmm0, A_RES(%rbp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      zf_loop

/* ---- artificial viscosity and output ---- */
visc:
        movq    S_F(%rbp), %rax
        leaq    3(%rax), %rdx
        imulq   $56, %rdx, %rdx
        addq    S_Q(%rbp), %rdx            /* rdx = &q[A][0], A = f-1 */
        leaq    56(%rdx), %rsi             /* rsi = &q[B][0], B = f   */
        movsd   8(%rdx), %xmm0             /* uA */
        subsd   8(%rsi), %xmm0             /* uA - uB */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   S_CV(%rbp), %xmm0
        movsd   %xmm0, S_NU(%rbp)          /* nu */
        WCELL   %rdx, A_FL                 /* W_A -> A_FL */
        WCELL   %rsi, A_FR                 /* W_B -> A_FR */

        movsd   S_NU(%rbp), %xmm7
        movq    $0, %rcx
out_loop:
        movsd   A_FL(%rbp,%rcx,8), %xmm0   /* W_A[k] */
        subsd   A_FR(%rbp,%rcx,8), %xmm0   /* - W_B[k] */
        mulsd   %xmm7, %xmm0
        addsd   A_RES(%rbp,%rcx,8), %xmm0  /* + F^R[k] */
        movsd   %xmm0, (%rbx,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      out_loop

        incq    S_F(%rbp)
        jmp     face_loop

/* ---- epilogue ---- */
all_done:
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_faceflux, .-spark_faceflux

/* ---- constants ---- */
        .section .rodata
        .p2align 3
c_eta:      .double 1e-99
c_tiny36:   .double 1e-36
c_085:      .double 0.85
c_s01:      .double 0.09999999999999997779553950749686919152736663818359375
c_075:      .double 0.75
c_05:       .double 0.5
c_one:      .double 1.0
c_zero:     .double 0.0
c_half:     .double 0.5
c_quarter:  .double 0.25
c_third:    .double 0.3333333333333333
c_sixth:    .double 0.16666666666666666
c_7_6:      .double 1.1666666666666667
c_11_6:     .double 1.8333333333333333
c_5_6:      .double 0.8333333333333334
c_13_12:    .double 1.0833333333333333
c_three:    .double 3.0
c_four:     .double 4.0
c_gp1:      .double 0.1
c_gp2:      .double 0.6
c_gp3:      .double 0.3
c_gm1:      .double 0.3
c_gm2:      .double 0.6
c_gm3:      .double 0.1

        .section .note.GNU-stack,"",@progbits
