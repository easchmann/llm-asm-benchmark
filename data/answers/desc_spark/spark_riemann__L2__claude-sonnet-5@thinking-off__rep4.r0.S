/* spark_riemann: HLLC/HLLE Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */
    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    movsd   %xmm0, 0(%rsp)        /* tiny saved */
    movq    %r8,  8(%rsp)         /* hybrid */
    movq    %rdi, 16(%rsp)        /* n */
    movq    %rsi, 24(%rsp)        /* qm */
    movq    %rdx, 32(%rsp)        /* qp */
    movq    %rcx, 40(%rsp)        /* shock */
    movq    %r9,  48(%rsp)        /* flux */

    xorq    %rbx, %rbx            /* f = 0 */

.Lloop:
    movq    16(%rsp), %rax
    cmpq    %rax, %rbx
    jg      .Ldone

    /* cell indices: left cell = f-1 -> array index f (since offset +1)
       right cell = f -> array index f+1 */
    movq    %rbx, %r10             /* r10 = f  (left array index) */
    leaq    1(%rbx), %r11          /* r11 = f+1 (right array index) */

    /* load shock flags */
    movq    40(%rsp), %rax
    movq    (%rax,%r10,8), %r12    /* shock_L */
    movq    (%rax,%r11,8), %r13    /* shock_R */

    /* pointers to left state: qp[7*r10 + v], right: qm[7*r11 + v] */
    movq    32(%rsp), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax
    leaq    (%rax,%r10,8), %rax    /* rax = qp + 7*r10 doubles => qp + 56*r10 bytes */
    movq    %rax, %r14             /* left ptr (base of 7 doubles) */

    movq    24(%rsp), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    leaq    (%rax,%r11,8), %rax
    movq    %rax, %r15             /* right ptr */

    /* load left state into xmm: rho,u,v,w,p,gamma,eps */
    movsd   0(%r14), %xmm1     /* rhoL */
    movsd   8(%r14), %xmm2     /* uL */
    movsd   16(%r14), %xmm3    /* vL */
    movsd   24(%r14), %xmm4    /* wL */
    movsd   32(%r14), %xmm5    /* pL */
    movsd   40(%r14), %xmm6    /* gammaL */
    movsd   48(%r14), %xmm7    /* epsL */

    /* load right state */
    movsd   0(%r15), %xmm8     /* rhoR */
    movsd   8(%r15), %xmm9     /* uR */
    movsd   16(%r15), %xmm10   /* vR */
    movsd   24(%r15), %xmm11   /* wR */
    movsd   32(%r15), %xmm12   /* pR */
    movsd   40(%r15), %xmm13   /* gammaR */
    movsd   48(%r15), %xmm14  /* epsR */

    /* save all these to stack area because we need many registers later */
    movsd   %xmm1, 64(%rsp)
    movsd   %xmm2, 72(%rsp)
    movsd   %xmm3, 80(%rsp)
    movsd   %xmm4, 88(%rsp)
    movsd   %xmm5, 96(%rsp)
    movsd   %xmm6, 104(%rsp)
    movsd   %xmm7, 112(%rsp)
    movsd   %xmm8, 120(%rsp)
    movsd   %xmm9, 128(%rsp)
    movsd   %xmm10, 136(%rsp)
    movsd   %xmm11, 144(%rsp)
    movsd   %xmm12, 152(%rsp)
    movsd   %xmm13, 160(%rsp)
    movsd   %xmm14, 168(%rsp)

    /* check validity: tiny checks */
    movsd   0(%rsp), %xmm0      /* tiny */
    xorpd   %xmm15, %xmm15      /* zero */

    /* define macro-like check inline for rhoL */
    /* cond_bad = (0<rho<tau) is bad means valid only if rho<=0 (not possible, rho positive per spec but check anyway) or rho>=tau */
    /* Actually rule: if (0<rho<tau)||(0<p<tau) for either side -> flux=0.
       Since rho,p are stated positive, "0<rho" is always true, so this reduces to rho<tau or p<tau check failing validity. */

    xorq    %r8, %r8   /* bad flag = 0 */

    movsd   64(%rsp), %xmm0
    comisd  0(%rsp), %xmm0      /* rhoL vs tiny */
    jae     1f
    movq    $1, %r8
1:
    movsd   96(%rsp), %xmm0
    comisd  0(%rsp), %xmm0      /* pL vs tiny */
    jae     2f
    movq    $1, %r8
2:
    movsd   120(%rsp), %xmm0
    comisd  0(%rsp), %xmm0      /* rhoR vs tiny */
    jae     3f
    movq    $1, %r8
3:
    movsd   152(%rsp), %xmm0
    comisd  0(%rsp), %xmm0      /* pR vs tiny */
    jae     4f
    movq    $1, %r8
4:
    testq   %r8, %r8
    jnz     .Lzero_flux

    /* compute aL2 = gammaL*pL/rhoL, cL = sqrt */
    movsd   104(%rsp), %xmm0    /* gammaL */
    mulsd   96(%rsp), %xmm0     /* * pL */
    divsd   64(%rsp), %xmm0     /* / rhoL */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 176(%rsp)    /* cL */

    movsd   160(%rsp), %xmm0    /* gammaR */
    mulsd   152(%rsp), %xmm0    /* *pR */
    divsd   120(%rsp), %xmm0    /* /rhoR */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 184(%rsp)    /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   72(%rsp), %xmm0     /* uL */
    subsd   176(%rsp), %xmm0    /* uL-cL */
    movsd   128(%rsp), %xmm1    /* uR */
    subsd   184(%rsp), %xmm1    /* uR-cR */
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, 192(%rsp)    /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   72(%rsp), %xmm0
    addsd   176(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    addsd   184(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 200(%rsp)    /* SR */

    /* E_L = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   $0x3fe0000000000000(%rip), %xmm0   /* placeholder, fixed below */
    nop

    /* The literal mulsd above with rip-relative constant needs an actual
       memory operand; implement 0.5 multiply via addition instead. */

    jmp .Lcompute_EL_fix

.Lcompute_EL_fix:
    /* recompute properly without bad constant load */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   %xmm0, %xmm1
    /* xmm0 currently = rho*(u^2+v^2+w^2)*2 ; want half of rho*(...) */
    /* redo cleanly: */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   88(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   64(%rsp), %xmm0         /* rho*(u^2+v^2+w^2) */
    movsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm2             /* 2x = not needed */
    /* use divsd by 2.0 via loading immediate constant through integer trick */
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm3
    mulsd   %xmm3, %xmm0             /* *0.5 */
    addsd   112(%rsp), %xmm0         /* + epsL */
    movsd   %xmm0, 208(%rsp)         /* E_L */

    /* E_R */
    movsd   128(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   144(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   120(%rsp), %xmm0
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm3
    mulsd   %xmm3, %xmm0
    addsd   168(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)         /* E_R */

    /* F_L components: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL) */
    movsd   64(%rsp), %xmm0   /* rhoL */
    mulsd   72(%rsp), %xmm0   /* *uL */
    movsd   %xmm0, 224(%rsp)  /* FL0 = rhoL*uL */

    movsd   224(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0   /* rhoL*uL*uL */
    addsd   96(%rsp), %xmm0   /* +pL */
    movsd   %xmm0, 232(%rsp)  /* FL1 */

    movsd   224(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0   /* rhoL*uL*vL */
    movsd   %xmm0, 240(%rsp)  /* FL2 */

    movsd   224(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0   /* rhoL*uL*wL */
    movsd   %xmm0, 248(%rsp)  /* FL3 */

    movsd   208(%rsp), %xmm0  /* E_L */
    addsd   96(%rsp), %xmm0   /* +pL */
    mulsd   72(%rsp), %xmm0   /* *uL */
    movsd   %xmm0, 256(%rsp)  /* FL4 */

    /* F_R components */
    movsd   120(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)  /* FR0 */

    movsd   264(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)  /* FR1 */

    movsd   264(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)  /* FR2 */

    movsd   264(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)  /* FR3 */

    movsd   216(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)  /* FR4 */

    /* U_L: rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L */
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)        /* UL0 */
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)        /* UL1 = rhoL*uL */
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)        /* UL2 */
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)        /* UL3 */
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)        /* UL4 */

    /* U_R */
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)
    movsd   120(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   120(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)

    /* Decide: use HLLE if hybrid!=0 and (shockL||shockR) */
    xorq    %rax, %rax
    movq    8(%rsp), %rcx
    testq   %rcx, %rcx
    jz      .Luse_hllc
    testq   %r12, %r12
    jnz     .Luse_hlle
    testq   %r13, %r13
    jnz     .Luse_hlle
    jmp     .Luse_hllc

.Luse_hlle:
    /* F_HLLE */
    movsd   192(%rsp), %xmm0  /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhlle_FL        /* SL>0 */

    movsd   200(%rsp), %xmm0  /* SR */
    comisd  %xmm1, %xmm0
    jb      .Lhlle_FR         /* SL<=0 and SR<0 */

    /* middle case */
    movsd   200(%rsp), %xmm10  /* SR */
    movsd   192(%rsp), %xmm11  /* SL */
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12      /* SR - SL */

    movq    $0, %r9d
.Lhlle_loop:
    movsd   224(%rsp,%r9,8), %xmm0   /* FL[i] */
    mulsd   %xmm10, %xmm0            /* SR*FL */
    movsd   264(%rsp,%r9,8), %xmm1   /* FR[i] */
    mulsd   %xmm11, %xmm1            /* SL*FR */
    subsd   %xmm1, %xmm0              /* SR*FL - SL*FR */

    movsd   344(%rsp,%r9,8), %xmm2   /* UR[i] */
    subsd   304(%rsp,%r9,8), %xmm2   /* UR-UL */
    mulsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2             /* SR*SL*(UR-UL) */
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0

    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)

    incq    %r9
    cmpq    $5, %r9
    jl      .Lhlle_loop
    jmp     .Lnext

.Lhlle_FL:
    movq    $0, %r9
.Lhlle_FL_loop:
    movsd   224(%rsp,%r9,8), %xmm0
    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    incq    %r9
    cmpq    $5, %r9
    jl      .Lhlle_FL_loop
    jmp     .Lnext

.Lhlle_FR:
    movq    $0, %r9
.Lhlle_FR_loop:
    movsd   264(%rsp,%r9,8), %xmm0
    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    incq    %r9
    cmpq    $5, %r9
    jl      .Lhlle_FR_loop
    jmp     .Lnext

.Luse_hllc:
    /* compute q* */
    /* numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd   200(%rsp), %xmm0   /* SR */
    subsd   128(%rsp), %xmm0   /* SR-uR */
    movsd   120(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1   /* rhoR*uR */
    mulsd   %xmm0, %xmm1       /* rhoR*uR*(SR-uR) */
    movsd   %xmm1, 384(%rsp)   /* term1 */

    movsd   192(%rsp), %xmm0   /* SL */
    subsd   72(%rsp), %xmm0    /* SL-uL */
    movsd   64(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1    /* rhoL*uL */
    mulsd   %xmm0, %xmm1       /* rhoL*uL*(SL-uL) */
    movsd   %xmm1, 392(%rsp)   /* term2 */

    movsd   384(%rsp), %xmm0
    subsd   392(%rsp), %xmm0
    addsd   96(%rsp), %xmm0    /* +pL */
    subsd   152(%rsp), %xmm0   /* -pR */
    movsd   %xmm0, 400(%rsp)   /* numerator */

    /* denominator = rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd   200(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)

    movsd   192(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)

    movsd   408(%rsp), %xmm0
    subsd   416(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)   /* denom */

    movsd   400(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)   /* qstar */

    /* N_L = SL - uL, N_R = SR - uR */
    movsd   192(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)   /* NL */

    movsd   200(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)   /* NR */

    /* D_L = SL - qstar, D_R = SR - qstar */
    movsd   192(%rsp), %xmm0
    subsd   432(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)   /* DL */

    movsd   200(%rsp), %xmm0
    subsd   432(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)   /* DR */

    /* p* = rhoL*NL*(qstar-uL)+pL */
    movsd   432(%rsp), %xmm0
    subsd   72(%rsp), %xmm0    /* qstar-uL */
    mulsd   440(%rsp), %xmm0   /* *NL */
    mulsd   64(%rsp), %xmm0    /* *rhoL */
    addsd   96(%rsp), %xmm0    /* +pL */
    movsd   %xmm0, 472(%rsp)   /* pstar */

    /* U*_L: rho*_L = rhoL*NL/DL */
    movsd   64(%rsp), %xmm0
    mulsd   440(%rsp), %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp)   /* rhostarL */

    movsd   480(%rsp), %xmm0
    mulsd   432(%rsp), %xmm0
    movsd   %xmm0, 488(%rsp)   /* ustarL_mom = rhostarL*qstar */

    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0    /* rhoL*vL */
    mulsd   440(%rsp), %xmm0   /* *NL */
    divsd   456(%rsp), %xmm0   /* /DL */
    movsd   %xmm0, 496(%rsp)   /* vstarL_mom */

    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    mulsd   440(%rsp), %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 504(%rsp)   /* wstarL_mom */

    movsd   208(%rsp), %xmm0   /* EL */
    mulsd   440(%rsp), %xmm0   /* *NL */
    movsd   472(%rsp), %xmm1
    mulsd   432(%rsp), %xmm1   /* pstar*qstar */
    addsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1    /* pL*uL */
    subsd   %xmm1, %xmm0
    divsd   456(%rsp), %xmm0
    movsd   %xmm0, 512(%rsp)   /* EstarL */

    /* U*_R */
    movsd   120(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    divsd   464(%rsp), %xmm0
    movsd   %xmm0, 520(%rsp)   /* rhostarR */

    movsd   520(%rsp), %xmm0
    mulsd   432(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)   /* ustarR_mom */

    movsd   120(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    divsd   464(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)   /* vstarR_mom */

    movsd   120(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    divsd   464(%rsp), %xmm0
    movsd   %xmm0, 544(%rsp)   /* wstarR_mom */

    movsd   216(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   432(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   464(%rsp), %xmm0
    movsd   %xmm0, 552(%rsp)   /* EstarR */

    /* Decide branch for HLLC */
    movsd   192(%rsp), %xmm0  /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_FL   /* SL >= 0 */

    movsd   432(%rsp), %xmm0  /* qstar */
    comisd  %xmm1, %xmm0
    jae     .Lhllc_starL  /* SL<0 and qstar>=0 */

    movsd   200(%rsp), %xmm0  /* SR */
    comisd  %xmm1, %xmm0
    jae     .Lhllc_starR  /* SL<0,qstar<0,SR>=0 */

    jmp     .Lhllc_FR

.Lhllc_FL:
    movq    $0, %r9
.Lhllc_FL_loop:
    movsd   224(%rsp,%r9,8), %xmm0
    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    incq    %r9
    cmpq    $5, %r9
    jl      .Lhllc_FL_loop
    jmp     .Lnext

.Lhllc_FR:
    movq    $0, %r9
.Lhllc_FR_loop:
    movsd   264(%rsp,%r9,8), %xmm0
    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    incq    %r9
    cmpq    $5, %r9
    jl      .Lhllc_FR_loop
    jmp     .Lnext

.Lhllc_starL:
    /* F_L + SL*(Ustar_L - U_L), component order matches FL0..4, UL0..4 */
    movsd   192(%rsp), %xmm10  /* SL */

    movsd   480(%rsp), %xmm0
    subsd   304(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   224(%rsp), %xmm0
    movsd   %xmm0, 560(%rsp)

    movsd   488(%rsp), %xmm0
    subsd   312(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   232(%rsp), %xmm0
    movsd   %xmm0, 568(%rsp)

    movsd   496(%rsp), %xmm0
    subsd   320(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   240(%rsp), %xmm0
    movsd   %xmm0, 576(%rsp)

    movsd   504(%rsp), %xmm0
    subsd   328(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   248(%rsp), %xmm0
    movsd   %xmm0, 584(%rsp)

    movsd   512(%rsp), %xmm0
    subsd   336(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   256(%rsp), %xmm0
    movsd   %xmm0, 592(%rsp)

    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    movsd   560(%rsp), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   568(%rsp), %xmm0
    movsd   %xmm0, 8(%rax,%rcx,8)
    movsd   576(%rsp), %xmm0
    movsd   %xmm0, 16(%rax,%rcx,8)
    movsd   584(%rsp), %xmm0
    movsd   %xmm0, 24(%rax,%rcx,8)
    movsd   592(%rsp), %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)
    jmp     .Lnext

.Lhllc_starR:
    movsd   200(%rsp), %xmm10  /* SR */

    movsd   520(%rsp), %xmm0
    subsd   344(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   264(%rsp), %xmm0
    movsd   %xmm0, 560(%rsp)

    movsd   528(%rsp), %xmm0
    subsd   352(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   272(%rsp), %xmm0
    movsd   %xmm0, 568(%rsp)

    movsd   536(%rsp), %xmm0
    subsd   360(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   280(%rsp), %xmm0
    movsd   %xmm0, 576(%rsp)

    movsd   544(%rsp), %xmm0
    subsd   368(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   288(%rsp), %xmm0
    movsd   %xmm0, 584(%rsp)

    movsd   552(%rsp), %xmm0
    subsd   376(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   296(%rsp), %xmm0
    movsd   %xmm0, 592(%rsp)

    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    movsd   560(%rsp), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   568(%rsp), %xmm0
    movsd   %xmm0, 8(%rax,%rcx,8)
    movsd   576(%rsp), %xmm0
    movsd   %xmm0, 16(%rax,%rcx,8)
    movsd   584(%rsp), %xmm0
    movsd   %xmm0, 24(%rax,%rcx,8)
    movsd   592(%rsp), %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)
    jmp     .Lnext

.Lzero_flux:
    movq    48(%rsp), %rax
    movq    %rbx, %rcx
    imulq   $5, %rcx, %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   %xmm0, 8(%rax,%rcx,8)
    movsd   %xmm0, 16(%rax,%rcx,8)
    movsd   %xmm0, 24(%rax,%rcx,8)
    movsd   %xmm0, 32(%rax,%rcx,8)

.Lnext:
    incq    %rbx
    jmp     .Lloop

.Ldone:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann
