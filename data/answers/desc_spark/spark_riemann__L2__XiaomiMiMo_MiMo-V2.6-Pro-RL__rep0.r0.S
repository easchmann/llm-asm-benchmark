/* spark_riemann
 *
 *   void spark_riemann(long n, const double *qm, const double *qp,
 *                      const long *shock, long hybrid, double tiny,
 *                      double *flux);
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 *   rdi = n          rsi = qm         rdx = qp
 *   rcx = shock      r8  = hybrid     xmm0 = tiny     r9 = flux
 *
 * Scratch frame (400 bytes, rsp-relative):
 *
 *   base   0 : left  state block  (cell f-1, from qp)
 *   base 144 : right state block  (cell f  , from qm)
 *   each block (18 doubles):
 *       +0  rho        +8  u        +16 v        +24 w
 *      +32  p         +40 c        +48 E
 *      +56  U0=rho    +64 U1=rho u  +72 U2=rho v  +80 U3=rho w  +88 U4=E
 *      +96  F0=rho u  +104 F1=rho u u + p  +112 F2=rho u v
 *     +120  F3=rho u w  +128 F4=(E+p) u      +136 spare
 *
 *   288 : S_L     296 : S_R     304 : q*     312 : p*
 *   320 : tiny    336 : 0.5 constant
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* PROC_SIDE : process one side.
 *   %rbx = pointer to the 7-doubles state (rho,u,v,w,p,gamma,eps)
 *   %rax = pointer to the 18-double output block
 *   clobbers xmm0 - xmm9
 */
        .macro  PROC_SIDE
        movsd   0(%rbx), %xmm0          /* rho   */
        movsd   8(%rbx), %xmm1          /* u     */
        movsd   16(%rbx), %xmm2         /* v     */
        movsd   24(%rbx), %xmm3         /* w     */
        movsd   32(%rbx), %xmm4         /* p     */
        movsd   40(%rbx), %xmm5         /* gamma */
        /* c = sqrt(gamma*p/rho) */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        /* E = 0.5*rho*(u^2+v^2+w^2) + eps */
        movsd   %xmm1, %xmm6
        mulsd   %xmm1, %xmm6            /* u^2 */
        movsd   %xmm2, %xmm7
        mulsd   %xmm2, %xmm7            /* v^2 */
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7            /* w^2 */
        addsd   %xmm7, %xmm6            /* |u|^2 */
        mulsd   %xmm0, %xmm6            /* rho |u|^2 */
        mulsd   336(%rsp), %xmm6        /* 0.5 rho |u|^2 */
        addsd   48(%rbx), %xmm6         /* + eps = E */
        /* rho*u */
        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        /* scalars */
        movsd   %xmm0, 0(%rax)
        movsd   %xmm1, 8(%rax)
        movsd   %xmm2, 16(%rax)
        movsd   %xmm3, 24(%rax)
        movsd   %xmm4, 32(%rax)
        movsd   %xmm5, 40(%rax)
        movsd   %xmm6, 48(%rax)
        /* U = (rho, rho u, rho v, rho w, E) */
        movsd   %xmm0, 56(%rax)         /* rho */
        movsd   %xmm7, 64(%rax)         /* rho u */
        movsd   %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 72(%rax)         /* rho v */
        movsd   %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 80(%rax)         /* rho w */
        movsd   %xmm6, 88(%rax)         /* E */
        /* F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u) */
        movsd   %xmm7, 96(%rax)         /* rho u */
        movsd   %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 104(%rax)        /* rho u u + p */
        movsd   %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 112(%rax)        /* rho u v */
        movsd   %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 120(%rax)        /* rho u w */
        movsd   %xmm6, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 128(%rax)        /* (E+p) u */
        .endm

/* HLLE_COMP out, fl, fr, ul, ur
 *   xmm0 = S_R*S_L , xmm1 = S_R - S_L , xmm10 = S_L , xmm11 = S_R
 *   result is stored to out(%r9)
 */
        .macro  HLLE_COMP out, fl, fr, ul, ur
        movsd   %xmm11, %xmm2           /* S_R */
        mulsd   \fl(%rsp), %xmm2        /* S_R * F_L */
        movsd   %xmm10, %xmm3           /* S_L */
        mulsd   \fr(%rsp), %xmm3        /* S_L * F_R */
        subsd   %xmm3, %xmm2
        movsd   \ur(%rsp), %xmm3        /* U_R */
        subsd   \ul(%rsp), %xmm3        /* U_R - U_L */
        mulsd   %xmm0, %xmm3            /* S_R S_L (U_R - U_L) */
        addsd   %xmm3, %xmm2
        divsd   %xmm1, %xmm2            /* /(S_R - S_L) */
        movsd   %xmm2, \out(%r9)
        .endm

spark_riemann:
        pushq   %rbx
        subq    $400, %rsp

        movsd   %xmm0, 320(%rsp)                /* tiny */
        movabsq $0x3FE0000000000000, %rax       /* 0.5 as double */
        movq    %rax, 336(%rsp)

        leaq    56(%rsi), %rsi                  /* &qm[cell 0]  = left face state of face 0 */
        leaq    8(%rcx), %r10                   /* &shock[cell 0] */
        xorl    %r11d, %r11d                    /* f = 0 */
        /* rdx = &qp[cell -1] , rcx = &shock[cell -1] , r9 = flux */

.Lface:
        /* ---- guard: if min(rho_L,p_L,rho_R,p_R) < tiny -> zero flux
         * (all densities/pressures are positive, so "0 < x < tiny"
         * is equivalent to "x < tiny") */
        movsd   0(%rdx), %xmm0                  /* rho_L */
        movsd   32(%rdx), %xmm1                 /* p_L */
        minsd   %xmm1, %xmm0
        movsd   0(%rsi), %xmm2                  /* rho_R */
        movsd   32(%rsi), %xmm3                 /* p_R */
        minsd   %xmm3, %xmm2
        minsd   %xmm2, %xmm0
        ucomisd 320(%rsp), %xmm0                /* compare with tiny */
        jb      .Lzero

        /* ---- left and right states */
        movq    %rdx, %rbx
        leaq    (%rsp), %rax
        PROC_SIDE
        movq    %rsi, %rbx
        leaq    144(%rsp), %rax
        PROC_SIDE

        /* ---- signal speeds */
        movsd   8(%rsp), %xmm0
        subsd   40(%rsp), %xmm0                 /* u_L - c_L */
        movsd   152(%rsp), %xmm1
        subsd   184(%rsp), %xmm1                /* u_R - c_R */
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 288(%rsp)                /* S_L */

        movsd   8(%rsp), %xmm0
        addsd   40(%rsp), %xmm0                 /* u_L + c_L */
        movsd   152(%rsp), %xmm1
        addsd   184(%rsp), %xmm1                /* u_R + c_R */
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 296(%rsp)                /* S_R */

        /* ---- solver choice */
        testq   %r8, %r8                        /* hybrid */
        je      .Lhllc
        movq    (%rcx), %rax                    /* shock of cell f-1 */
        orq     (%r10), %rax                    /* or shock of cell f */
        je      .Lhllc

/* ============================ HLLE ============================ */
.Lhlle:
        movsd   288(%rsp), %xmm10               /* S_L */
        movsd   296(%rsp), %xmm11               /* S_R */
        pxor    %xmm8, %xmm8                    /* 0.0 */
        ucomisd %xmm8, %xmm10                   /* S_L ? 0 */
        ja      .Lstore_L                       /* S_L > 0  -> F_L */
        ucomisd %xmm8, %xmm11                   /* S_R ? 0 */
        jb      .Lstore_R                       /* S_R < 0  -> F_R */
        movsd   %xmm11, %xmm0
        mulsd   %xmm10, %xmm0                   /* S_R*S_L */
        movsd   %xmm11, %xmm1
        subsd   %xmm10, %xmm1                   /* S_R - S_L */
        HLLE_COMP  0,   96, 240,  56, 200
        HLLE_COMP  8,  104, 248,  64, 208
        HLLE_COMP 16,  112, 256,  72, 216
        HLLE_COMP 24,  120, 264,  80, 224
        HLLE_COMP 32,  128, 272,  88, 232
        jmp     .Lnext

/* ============================ HLLC ============================ */
.Lhllc:
        /* N_L = S_L - u_L , N_R = S_R - u_R */
        movsd   288(%rsp), %xmm0
        subsd   8(%rsp), %xmm0                  /* N_L */
        movsd   296(%rsp), %xmm1
        subsd   152(%rsp), %xmm1                /* N_R */
        /* q* */
        movsd   240(%rsp), %xmm2                /* rho_R u_R */
        mulsd   %xmm1, %xmm2
        movsd   96(%rsp), %xmm3                 /* rho_L u_L */
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%rsp), %xmm2                 /* + p_L */
        subsd   176(%rsp), %xmm2                /* - p_R */
        movsd   144(%rsp), %xmm3                /* rho_R */
        mulsd   %xmm1, %xmm3
        movsd   0(%rsp), %xmm4                  /* rho_L */
        mulsd   %xmm0, %xmm4                    /* rho_L N_L */
        subsd   %xmm4, %xmm3                    /* denominator */
        divsd   %xmm3, %xmm2                    /* q* */
        movsd   %xmm2, 304(%rsp)
        /* p* = rho_L N_L (q* - u_L) + p_L */
        subsd   8(%rsp), %xmm2                  /* q* - u_L */
        mulsd   %xmm4, %xmm2
        addsd   32(%rsp), %xmm2
        movsd   %xmm2, 312(%rsp)                /* p* */

        pxor    %xmm8, %xmm8                    /* 0.0 */
        movsd   288(%rsp), %xmm10               /* S_L */
        ucomisd %xmm8, %xmm10                   /* S_L ? 0 */
        jae     .Lstore_L                       /* S_L >= 0 */
        movsd   304(%rsp), %xmm12               /* q* */
        ucomisd %xmm8, %xmm12                   /* q* ? 0 */
        jae     .Lstar_L
        movsd   296(%rsp), %xmm11               /* S_R */
        ucomisd %xmm8, %xmm11                   /* S_R ? 0 */
        jae     .Lstar_R
        jmp     .Lstore_R

/* ---- F = F_L + S_L (U*_L - U_L) ---- */
.Lstar_L:
        movsd   288(%rsp), %xmm10               /* S_L */
        movsd   304(%rsp), %xmm12               /* q* */
        movsd   312(%rsp), %xmm13               /* p* */
        movsd   %xmm10, %xmm0
        subsd   8(%rsp), %xmm0                  /* N_L = S_L - u_L */
        movsd   %xmm10, %xmm1
        subsd   %xmm12, %xmm1                   /* D_L = S_L - q* */
        movsd   0(%rsp), %xmm2                  /* rho_L */
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* rho*_L */
        /* mass */
        movsd   %xmm2, %xmm3
        subsd   0(%rsp), %xmm3                  /* rho*_L - rho_L */
        mulsd   %xmm10, %xmm3
        addsd   96(%rsp), %xmm3                 /* + F0_L */
        movsd   %xmm3, 0(%r9)
        /* x-momentum */
        movsd   %xmm2, %xmm3
        mulsd   %xmm12, %xmm3                   /* rho*_L q* */
        subsd   64(%rsp), %xmm3                 /* - rho_L u_L */
        mulsd   %xmm10, %xmm3
        addsd   104(%rsp), %xmm3
        movsd   %xmm3, 8(%r9)
        /* y-momentum */
        movsd   72(%rsp), %xmm3                 /* rho_L v_L */
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3                    /* rho_L v_L N_L / D_L */
        subsd   72(%rsp), %xmm3
        mulsd   %xmm10, %xmm3
        addsd   112(%rsp), %xmm3
        movsd   %xmm3, 16(%r9)
        /* z-momentum */
        movsd   80(%rsp), %xmm3                 /* rho_L w_L */
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        subsd   80(%rsp), %xmm3
        mulsd   %xmm10, %xmm3
        addsd   120(%rsp), %xmm3
        movsd   %xmm3, 24(%r9)
        /* energy */
        movsd   48(%rsp), %xmm3                 /* E_L */
        mulsd   %xmm0, %xmm3                    /* E_L N_L */
        movsd   %xmm12, %xmm4
        mulsd   %xmm13, %xmm4                   /* p* q* */
        addsd   %xmm4, %xmm3
        movsd   32(%rsp), %xmm4                 /* p_L */
        mulsd   8(%rsp), %xmm4                  /* p_L u_L */
        subsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3                    /* E*_L */
        subsd   88(%rsp), %xmm3                 /* - E_L */
        mulsd   %xmm10, %xmm3
        addsd   128(%rsp), %xmm3
        movsd   %xmm3, 32(%r9)
        jmp     .Lnext

/* ---- F = F_R + S_R (U*_R - U_R) ---- */
.Lstar_R:
        movsd   296(%rsp), %xmm10               /* S_R */
        movsd   304(%rsp), %xmm12               /* q* */
        movsd   312(%rsp), %xmm13               /* p* */
        movsd   %xmm10, %xmm0
        subsd   152(%rsp), %xmm0                /* N_R = S_R - u_R */
        movsd   %xmm10, %xmm1
        subsd   %xmm12, %xmm1                   /* D_R = S_R - q* */
        movsd   144(%rsp), %xmm2                /* rho_R */
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* rho*_R */
        /* mass */
        movsd   %xmm2, %xmm3
        subsd   144(%rsp), %xmm3                /* rho*_R - rho_R */
        mulsd   %xmm10, %xmm3
        addsd   240(%rsp), %xmm3                /* + F0_R */
        movsd   %xmm3, 0(%r9)
        /* x-momentum */
        movsd   %xmm2, %xmm3
        mulsd   %xmm12, %xmm3                   /* rho*_R q* */
        subsd   208(%rsp), %xmm3                /* - rho_R u_R */
        mulsd   %xmm10, %xmm3
        addsd   248(%rsp), %xmm3
        movsd   %xmm3, 8(%r9)
        /* y-momentum */
        movsd   216(%rsp), %xmm3                /* rho_R v_R */
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3                    /* rho_R v_R N_R / D_R */
        subsd   216(%rsp), %xmm3
        mulsd   %xmm10, %xmm3
        addsd   256(%rsp), %xmm3
        movsd   %xmm3, 16(%r9)
        /* z-momentum */
        movsd   224(%rsp), %xmm3                /* rho_R w_R */
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        subsd   224(%rsp), %xmm3
        mulsd   %xmm10, %xmm3
        addsd   264(%rsp), %xmm3
        movsd   %xmm3, 24(%r9)
        /* energy */
        movsd   192(%rsp), %xmm3                /* E_R */
        mulsd   %xmm0, %xmm3                    /* E_R N_R */
        movsd   %xmm12, %xmm4
        mulsd   %xmm13, %xmm4                   /* p* q* */
        addsd   %xmm4, %xmm3
        movsd   176(%rsp), %xmm4                /* p_R */
        mulsd   152(%rsp), %xmm4                /* p_R u_R */
        subsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3                    /* E*_R */
        subsd   232(%rsp), %xmm3                /* - E_R */
        mulsd   %xmm10, %xmm3
        addsd   272(%rsp), %xmm3
        movsd   %xmm3, 32(%r9)
        jmp     .Lnext

/* ---- plain copies of F_L / F_R ---- */
.Lstore_L:
        movupd  96(%rsp), %xmm0
        movupd  %xmm0, 0(%r9)
        movupd  112(%rsp), %xmm0
        movupd  %xmm0, 16(%r9)
        movsd   128(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext

.Lstore_R:
        movupd  240(%rsp), %xmm0
        movupd  %xmm0, 0(%r9)
        movupd  256(%rsp), %xmm0
        movupd  %xmm0, 16(%r9)
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lnext

/* ---- degenerate density/pressure -> zero flux ---- */
.Lzero:
        pxor    %xmm0, %xmm0
        movupd  %xmm0, 0(%r9)
        movupd  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)
        /* fall through */

.Lnext:
        addq    $56, %rdx                       /* next left state  (-1 -> 0 -> ...) */
        addq    $56, %rsi                       /* next right state */
        addq    $8, %rcx                        /* shock of cell f-1 */
        addq    $8, %r10                        /* shock of cell f  */
        addq    $40, %r9                        /* next face        */
        addq    $1, %r11
        cmpq    %rdi, %r11                      /* f vs n */
        jle     .Lface

        addq    $400, %rsp
        popq    %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
