/* spark_riemann: HLLC/HLLE Riemann solver
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX only.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
 *
 * Face f in [0,n]:  left state = qp + 7*f, right state = qm + 7*(f+1),
 * shock flags shock[f] and shock[f+1], output flux + 5*f.
 *
 * Stack frame (rbp-relative), all 8-byte doubles:
 *   L: rho -128, u -120, v -112, w -104, p -96, E -88
 *   R: rho -80,  u -72,  v -64,  w -56,  p -48, E -40
 *   SL -32, SR -24, qs -16, ps -8
 */

        .section .rodata
        .align 8
.LC_half:
        .quad   0x3fe0000000000000      /* 0.5 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* stack slot symbols */
#define Lrho -128
#define Lu   -120
#define Lv   -112
#define Lw   -104
#define Lp    -96
#define LE    -88
#define Rrho  -80
#define Ru    -72
#define Rv    -64
#define Rw    -56
#define Rp    -48
#define RE    -40
#define sSL   -32
#define sSR   -24
#define sQS   -16
#define sPS    -8

spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        sub     $160, %rsp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12                  /* n       */
        mov     %rsi, %r13                  /* qm      */
        mov     %rdx, %r14                  /* qp      */
        mov     %rcx, %r15                  /* shock   */
        mov     %r9,  %rbx                  /* flux    */
        /* r8 = hybrid, xmm0 = tiny */
        vmovsd  %xmm0, %xmm0, %xmm15        /* xmm15 = tiny, preserved all loop */

        xor     %r10, %r10                  /* f = 0 */

/* ======================= face loop ======================= */
.Lface:
        mov     %r10, %rax
        imul    $56, %rax, %rax             /* 7 doubles * 8 bytes * f */
        lea     (%r14,%rax), %rsi           /* left  state ptr */
        lea     56(%r13,%rax), %rdi         /* right state ptr */

        mov     %r10, %r11
        imul    $40, %r11, %r11
        add     %rbx, %r11                  /* r11 = flux + 5*f */

        /* ---- load densities and pressures, apply the tiny test ---- */
        vmovsd   0(%rsi), %xmm0             /* rhoL */
        vmovsd  32(%rsi), %xmm1             /* pL   */
        vmovsd   0(%rdi), %xmm2             /* rhoR */
        vmovsd  32(%rdi), %xmm3             /* pR   */

        /* all four are > 0 by contract; "above 0 but below tiny" == "< tiny" */
        vucomisd %xmm15, %xmm0
        jb      .Lzero
        vucomisd %xmm15, %xmm1
        jb      .Lzero
        vucomisd %xmm15, %xmm2
        jb      .Lzero
        vucomisd %xmm15, %xmm3
        jb      .Lzero

        /* ---- left state -> frame ---- */
        vmovsd  %xmm0, Lrho(%rbp)
        vmovsd  %xmm1, Lp(%rbp)
        vmovsd   8(%rsi), %xmm4             /* uL */
        vmovsd  16(%rsi), %xmm5             /* vL */
        vmovsd  24(%rsi), %xmm6             /* wL */
        vmovsd  %xmm4, Lu(%rbp)
        vmovsd  %xmm5, Lv(%rbp)
        vmovsd  %xmm6, Lw(%rbp)

        /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eiL */
        vmulsd  %xmm4, %xmm4, %xmm7
        vmulsd  %xmm5, %xmm5, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm6, %xmm6, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm0, %xmm7, %xmm7
        vmulsd  .LC_half(%rip), %xmm7, %xmm7
        vaddsd  48(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, LE(%rbp)

        /* aL = sqrt(gammaL*pL/rhoL) */
        vmovsd  40(%rsi), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vdivsd  %xmm0, %xmm8, %xmm8
        vsqrtsd %xmm8, %xmm8, %xmm8         /* aL */

        /* ---- right state -> frame ---- */
        vmovsd  %xmm2, Rrho(%rbp)
        vmovsd  %xmm3, Rp(%rbp)
        vmovsd   8(%rdi), %xmm9             /* uR */
        vmovsd  16(%rdi), %xmm10            /* vR */
        vmovsd  24(%rdi), %xmm11            /* wR */
        vmovsd  %xmm9,  Ru(%rbp)
        vmovsd  %xmm10, Rv(%rbp)
        vmovsd  %xmm11, Rw(%rbp)

        vmulsd  %xmm9,  %xmm9,  %xmm12
        vmulsd  %xmm10, %xmm10, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm11, %xmm11, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm2,  %xmm12, %xmm12
        vmulsd  .LC_half(%rip), %xmm12, %xmm12
        vaddsd  48(%rdi), %xmm12, %xmm12
        vmovsd  %xmm12, RE(%rbp)

        vmovsd  40(%rdi), %xmm13
        vmulsd  %xmm3, %xmm13, %xmm13
        vdivsd  %xmm2, %xmm13, %xmm13
        vsqrtsd %xmm13, %xmm13, %xmm13      /* aR */

        /* ---- Davis wave speeds ---- */
        vsubsd  %xmm8,  %xmm4, %xmm14       /* uL - aL */
        vsubsd  %xmm13, %xmm9, %xmm7        /* uR - aR */
        vminsd  %xmm7, %xmm14, %xmm14       /* SL */
        vmovsd  %xmm14, sSL(%rbp)

        vaddsd  %xmm8,  %xmm4, %xmm7        /* uL + aL */
        vaddsd  %xmm13, %xmm9, %xmm8        /* uR + aR */
        vmaxsd  %xmm8, %xmm7, %xmm7         /* SR */
        vmovsd  %xmm7, sSR(%rbp)

        /* xmm14 = SL, xmm7 = SR from here */
        vxorpd  %xmm0, %xmm0, %xmm0         /* 0.0 */

        /* ---- hybrid && (shock[f] || shock[f+1]) ? ---- */
        test    %r8, %r8
        je      .Lhllc
        mov     (%r15,%r10,8), %rax
        or      8(%r15,%r10,8), %rax
        jne     .Lhlle

/* ======================= HLLC ======================= */
.Lhllc:
        vucomisd %xmm0, %xmm14              /* SL >= 0 -> left flux */
        jae     .Lleft
        vucomisd %xmm0, %xmm7               /* SR <  0 -> right flux */
        jb      .Lright

        /* AL = rhoL*(SL-uL), AR = rhoR*(SR-uR) */
        vsubsd  Lu(%rbp),  %xmm14, %xmm1
        vmulsd  Lrho(%rbp), %xmm1, %xmm1    /* AL */
        vsubsd  Ru(%rbp),  %xmm7,  %xmm2
        vmulsd  Rrho(%rbp), %xmm2, %xmm2    /* AR */

        /* qs = (AR*uR - AL*uL + pL - pR) / (AR - AL) */
        vmulsd  Ru(%rbp), %xmm2, %xmm3
        vmulsd  Lu(%rbp), %xmm1, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vaddsd  Lp(%rbp), %xmm3, %xmm3
        vsubsd  Rp(%rbp), %xmm3, %xmm3
        vsubsd  %xmm1, %xmm2, %xmm4         /* AR - AL */
        vdivsd  %xmm4, %xmm3, %xmm3         /* qs */
        vmovsd  %xmm3, sQS(%rbp)

        /* ps = AL*(qs - uL) + pL */
        vsubsd  Lu(%rbp), %xmm3, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vaddsd  Lp(%rbp), %xmm5, %xmm5
        vmovsd  %xmm5, sPS(%rbp)

        /* pick the side: qs >= 0 -> left/SL, else right/SR (SR >= 0 here) */
        vucomisd %xmm0, %xmm3
        jb      .Lstar_right

        /* ---- left star state ---- */
        lea     Lrho(%rbp), %rsi            /* side base: rho,u,v,w,p,E */
        vmovsd  %xmm14, %xmm14, %xmm13      /* S = SL */
        jmp     .Lstar

.Lstar_right:
        lea     Rrho(%rbp), %rsi
        vmovsd  %xmm7, %xmm7, %xmm13        /* S = SR */

/* Star-state flux for the chosen side.
 *   rsi -> rho(0) u(8) v(16) w(24) p(32) E(40)
 *   xmm13 = S, xmm3 = qs, xmm5 = ps, r11 = out
 *   d = S - qs ; r = (S-u)/d
 *   U*  = (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/d)
 *   out = F + S*(U* - U)
 */
.Lstar:
        vmovsd   0(%rsi), %xmm0             /* rho */
        vmovsd   8(%rsi), %xmm1             /* u   */
        vmovsd  32(%rsi), %xmm2             /* p   */

        vsubsd  %xmm3, %xmm13, %xmm4        /* d = S - qs */
        vsubsd  %xmm1, %xmm13, %xmm6        /* S - u */
        vdivsd  %xmm4, %xmm6, %xmm6         /* r */

        vmulsd  %xmm1, %xmm0, %xmm8         /* rho*u  = F0 = U1 */
        vmulsd  %xmm6, %xmm0, %xmm9         /* rho*r  = U*0 */

        /* mass */
        vsubsd  %xmm0, %xmm9, %xmm10        /* U*0 - rho */
        vmulsd  %xmm13, %xmm10, %xmm10
        vaddsd  %xmm8, %xmm10, %xmm10
        vmovsd  %xmm10, 0(%r11)

        /* x-momentum */
        vmulsd  %xmm1, %xmm8, %xmm10        /* rho*u*u */
        vaddsd  %xmm2, %xmm10, %xmm10       /* F1 */
        vmulsd  %xmm3, %xmm9, %xmm11        /* U*1 = rho*r*qs */
        vsubsd  %xmm8, %xmm11, %xmm11       /* U*1 - rho*u */
        vmulsd  %xmm13, %xmm11, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vmovsd  %xmm11, 8(%r11)

        /* y-momentum: F2 = rho*u*v, U2 = rho*v, U*2 = rho*v*r */
        vmovsd  16(%rsi), %xmm12            /* v */
        vmulsd  %xmm12, %xmm8,  %xmm10      /* F2 */
        vmulsd  %xmm12, %xmm0,  %xmm11      /* rho*v */
        vmulsd  %xmm6,  %xmm11, %xmm12      /* U*2 */
        vsubsd  %xmm11, %xmm12, %xmm12
        vmulsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12
        vmovsd  %xmm12, 16(%r11)

        /* z-momentum */
        vmovsd  24(%rsi), %xmm12            /* w */
        vmulsd  %xmm12, %xmm8,  %xmm10      /* F3 */
        vmulsd  %xmm12, %xmm0,  %xmm11      /* rho*w */
        vmulsd  %xmm6,  %xmm11, %xmm12      /* U*3 */
        vsubsd  %xmm11, %xmm12, %xmm12
        vmulsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12
        vmovsd  %xmm12, 24(%r11)

        /* energy: F4 = (E+p)*u, U*4 = E*r + (ps*qs - p*u)/d */
        vmovsd  40(%rsi), %xmm12            /* E */
        vaddsd  %xmm2, %xmm12, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10       /* F4 */
        vmulsd  %xmm3, %xmm5,  %xmm11       /* ps*qs */
        vmulsd  %xmm1, %xmm2,  %xmm9        /* p*u */
        vsubsd  %xmm9, %xmm11, %xmm11
        vdivsd  %xmm4, %xmm11, %xmm11       /* (ps*qs - p*u)/d */
        vmulsd  %xmm6, %xmm12, %xmm9        /* E*r */
        vaddsd  %xmm11, %xmm9, %xmm9        /* U*4 */
        vsubsd  %xmm12, %xmm9, %xmm9        /* U*4 - E */
        vmulsd  %xmm13, %xmm9, %xmm9
        vaddsd  %xmm10, %xmm9, %xmm9
        vmovsd  %xmm9, 32(%r11)
        jmp     .Lnext

/* ======================= HLLE ======================= */
.Lhlle:
        vucomisd %xmm0, %xmm14              /* SL > 0 -> left flux */
        ja      .Lleft
        vucomisd %xmm0, %xmm7               /* SR < 0 -> right flux */
        jb      .Lright

        /* out = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
        vsubsd  %xmm14, %xmm7, %xmm15       /* SR - SL  (tiny no longer needed) */
        vmulsd  %xmm14, %xmm7, %xmm12       /* SR*SL */

        /* rho*u on both sides (needed by components 0..3) */
        vmovsd  Lrho(%rbp), %xmm0
        vmovsd  Lu(%rbp),   %xmm1
        vmulsd  %xmm1, %xmm0, %xmm8         /* mL = rhoL*uL */
        vmovsd  Rrho(%rbp), %xmm2
        vmovsd  Ru(%rbp),   %xmm3
        vmulsd  %xmm3, %xmm2, %xmm9         /* mR = rhoR*uR */

        /* mass: FL=mL, FR=mR, UL=rhoL, UR=rhoR */
        vmulsd  %xmm7,  %xmm8, %xmm10
        vmulsd  %xmm14, %xmm9, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm0,  %xmm2, %xmm11
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm15, %xmm10, %xmm10
        vmovsd  %xmm10, 0(%r11)

        /* x-momentum: FL=mL*uL+pL, UL=mL */
        vmulsd  %xmm1, %xmm8, %xmm10
        vaddsd  Lp(%rbp), %xmm10, %xmm10
        vmulsd  %xmm7, %xmm10, %xmm10
        vmulsd  %xmm3, %xmm9, %xmm11
        vaddsd  Rp(%rbp), %xmm11, %xmm11
        vmulsd  %xmm14, %xmm11, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm8, %xmm9, %xmm11        /* mR - mL */
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm15, %xmm10, %xmm10
        vmovsd  %xmm10, 8(%r11)

        /* y-momentum: FL=mL*vL, UL=rhoL*vL */
        vmovsd  Lv(%rbp), %xmm4
        vmovsd  Rv(%rbp), %xmm5
        vmulsd  %xmm4, %xmm8, %xmm10
        vmulsd  %xmm7, %xmm10, %xmm10
        vmulsd  %xmm5, %xmm9, %xmm11
        vmulsd  %xmm14, %xmm11, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm5, %xmm2, %xmm11        /* rhoR*vR */
        vmulsd  %xmm4, %xmm0, %xmm13        /* rhoL*vL */
        vsubsd  %xmm13, %xmm11, %xmm11
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm15, %xmm10, %xmm10
        vmovsd  %xmm10, 16(%r11)

        /* z-momentum */
        vmovsd  Lw(%rbp), %xmm4
        vmovsd  Rw(%rbp), %xmm5
        vmulsd  %xmm4, %xmm8, %xmm10
        vmulsd  %xmm7, %xmm10, %xmm10
        vmulsd  %xmm5, %xmm9, %xmm11
        vmulsd  %xmm14, %xmm11, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm5, %xmm2, %xmm11
        vmulsd  %xmm4, %xmm0, %xmm13
        vsubsd  %xmm13, %xmm11, %xmm11
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm15, %xmm10, %xmm10
        vmovsd  %xmm10, 24(%r11)

        /* energy: FL=(EL+pL)*uL, UL=EL */
        vmovsd  LE(%rbp), %xmm4
        vmovsd  RE(%rbp), %xmm5
        vaddsd  Lp(%rbp), %xmm4, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm7, %xmm10, %xmm10
        vaddsd  Rp(%rbp), %xmm5, %xmm11
        vmulsd  %xmm3, %xmm11, %xmm11
        vmulsd  %xmm14, %xmm11, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm4, %xmm5, %xmm11        /* ER - EL */
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  %xmm15, %xmm10, %xmm10
        vmovsd  %xmm10, 32(%r11)

        /* xmm15 was reused: restore tiny before continuing */
        vmovsd  -136(%rbp), %xmm15
        jmp     .Lnext

/* =============== pure physical flux of one side =============== */
.Lleft:
        lea     Lrho(%rbp), %rsi
        jmp     .Lphys
.Lright:
        lea     Rrho(%rbp), %rsi
.Lphys:
        vmovsd   0(%rsi), %xmm0             /* rho */
        vmovsd   8(%rsi), %xmm1             /* u   */
        vmovsd  32(%rsi), %xmm2             /* p   */
        vmulsd  %xmm1, %xmm0, %xmm3         /* rho*u */
        vmovsd  %xmm3, 0(%r11)
        vmulsd  %xmm1, %xmm3, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r11)
        vmulsd  16(%rsi), %xmm3, %xmm4
        vmovsd  %xmm4, 16(%r11)
        vmulsd  24(%rsi), %xmm3, %xmm4
        vmovsd  %xmm4, 24(%r11)
        vmovsd  40(%rsi), %xmm4             /* E */
        vaddsd  %xmm2, %xmm4, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, 32(%r11)
        jmp     .Lnext

/* =============== degenerate (tiny) face =============== */
.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r11)
        vmovsd  %xmm0, 8(%r11)
        vmovsd  %xmm0, 16(%r11)
        vmovsd  %xmm0, 24(%r11)
        vmovsd  %xmm0, 32(%r11)

.Lnext:
        inc     %r10
        cmp     %r12, %r10
        jle     .Lface

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        mov     %rbp, %rsp
        pop     %rbp
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
