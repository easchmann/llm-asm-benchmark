/* call-id: 469996 */
/* spark_riemann: HLLC Riemann solver with HLLE switch
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 * x86-64 System V, AT&T syntax, SSE2/AVX only.
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* Stack slots (relative to %rbp), %rbp set after saving callee-saved regs:
 *   -8   n
 *   -16  hybrid
 *   -24  tiny
 *   Left state block  (base -32, descending):
 *   -32  rhoL   -40 uL   -48 vL   -56 wL   -64 pL   -72 epsL
 *   Right state block (base -80, descending):
 *   -80  rhoR   -88 uR   -96 vR  -104 wR  -112 pR  -120 epsR
 *   -128 SL     -136 SR
 *   -144 EL     -152 ER
 *   -160 NL     -168 NR
 *   -176 qstar  -184 pstar
 */

spark_riemann:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        push    %rbp
        mov     %rsp, %rbp
        sub     $208, %rsp

        mov     %rdi, -8(%rbp)          /* n */
        mov     %rsi, %r12              /* qm */
        mov     %rdx, %r13              /* qp */
        mov     %rcx, %r14              /* shock */
        mov     %r8,  -16(%rbp)         /* hybrid */
        mov     %r9,  %r15              /* flux */
        vmovsd  %xmm0, -24(%rbp)        /* tiny */

        xor     %ebx, %ebx              /* f = 0 */

/* ===================================================================== */
.Lface_loop:
        /* left state  = qp + 7*8*f        (cell f-1, right face) */
        /* right state = qm + 7*8*(f+1)    (cell f,   left  face) */
        imul    $56, %rbx, %rax
        lea     (%r13,%rax), %rsi       /* -> left  state */
        lea     56(%r12,%rax), %rdi     /* -> right state */

        imul    $40, %rbx, %rax
        lea     (%r15,%rax), %r10       /* -> flux[5*f] */

        /* ---------------- load both states ---------------- */
        vmovsd  0(%rsi),  %xmm1         /* rhoL */
        vmovsd  8(%rsi),  %xmm2         /* uL   */
        vmovsd  16(%rsi), %xmm3         /* vL   */
        vmovsd  24(%rsi), %xmm4         /* wL   */
        vmovsd  32(%rsi), %xmm5         /* pL   */
        vmovsd  40(%rsi), %xmm6         /* gL   */
        vmovsd  48(%rsi), %xmm7         /* epsL */

        vmovsd  0(%rdi),  %xmm8         /* rhoR */
        vmovsd  8(%rdi),  %xmm9         /* uR   */
        vmovsd  16(%rdi), %xmm10        /* vR   */
        vmovsd  24(%rdi), %xmm11        /* wR   */
        vmovsd  32(%rdi), %xmm12        /* pR   */
        vmovsd  40(%rdi), %xmm13        /* gR   */
        vmovsd  48(%rdi), %xmm14        /* epsR */

        /* --------- small density / pressure -> zero flux --------- */
        vmovsd  -24(%rbp), %xmm15       /* tiny */
        vcomisd %xmm15, %xmm1
        jb      .Lzero
        vcomisd %xmm15, %xmm5
        jb      .Lzero
        vcomisd %xmm15, %xmm8
        jb      .Lzero
        vcomisd %xmm15, %xmm12
        jb      .Lzero

        /* ---------------- spill primitives ---------------- */
        vmovsd  %xmm1,  -32(%rbp)
        vmovsd  %xmm2,  -40(%rbp)
        vmovsd  %xmm3,  -48(%rbp)
        vmovsd  %xmm4,  -56(%rbp)
        vmovsd  %xmm5,  -64(%rbp)
        vmovsd  %xmm7,  -72(%rbp)
        vmovsd  %xmm8,  -80(%rbp)
        vmovsd  %xmm9,  -88(%rbp)
        vmovsd  %xmm10, -96(%rbp)
        vmovsd  %xmm11, -104(%rbp)
        vmovsd  %xmm12, -112(%rbp)
        vmovsd  %xmm14, -120(%rbp)

        /* ---------------- sound speeds ---------------- */
        vmulsd  %xmm5,  %xmm6,  %xmm0   /* gL*pL */
        vdivsd  %xmm1,  %xmm0,  %xmm0   /* aL^2  */
        vsqrtsd %xmm0,  %xmm0,  %xmm0   /* cL    */
        vmulsd  %xmm12, %xmm13, %xmm15  /* gR*pR */
        vdivsd  %xmm8,  %xmm15, %xmm15  /* aR^2  */
        vsqrtsd %xmm15, %xmm15, %xmm15  /* cR    */

        /* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
        vsubsd  %xmm0,  %xmm2,  %xmm6
        vsubsd  %xmm15, %xmm9,  %xmm7
        vminsd  %xmm7,  %xmm6,  %xmm6   /* SL */
        vaddsd  %xmm0,  %xmm2,  %xmm13
        vaddsd  %xmm15, %xmm9,  %xmm14
        vmaxsd  %xmm14, %xmm13, %xmm13  /* SR */
        vmovsd  %xmm6,  -128(%rbp)
        vmovsd  %xmm13, -136(%rbp)

        /* ---------------- total energies ---------------- */
        vmulsd  %xmm2, %xmm2, %xmm0
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0
        vmulsd  %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0     /* |uL|^2 */
        vmulsd  %xmm1, %xmm0, %xmm0
        vmulsd  .Lhalf(%rip), %xmm0, %xmm0
        vaddsd  -72(%rbp), %xmm0, %xmm0 /* EL */
        vmovsd  %xmm0, -144(%rbp)

        vmulsd  %xmm9,  %xmm9,  %xmm0
        vmulsd  %xmm10, %xmm10, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0
        vmulsd  %xmm11, %xmm11, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0     /* |uR|^2 */
        vmulsd  %xmm8, %xmm0, %xmm0
        vmulsd  .Lhalf(%rip), %xmm0, %xmm0
        vaddsd  -120(%rbp), %xmm0, %xmm0 /* ER */
        vmovsd  %xmm0, -152(%rbp)

        /* ---------------- NL, NR ---------------- */
        vsubsd  %xmm2, %xmm6,  %xmm0    /* NL = SL - uL */
        vmovsd  %xmm0, -160(%rbp)
        vsubsd  %xmm9, %xmm13, %xmm7    /* NR = SR - uR */
        vmovsd  %xmm7, -168(%rbp)

        /* ---------------- q* ---------------- */
        vmulsd  %xmm8, %xmm9,  %xmm14   /* rhoR*uR */
        vmulsd  %xmm7, %xmm14, %xmm14   /* rhoR*uR*NR */
        vmulsd  %xmm1, %xmm2,  %xmm15   /* rhoL*uL */
        vmulsd  %xmm0, %xmm15, %xmm15   /* rhoL*uL*NL */
        vsubsd  %xmm15, %xmm14, %xmm14
        vaddsd  -64(%rbp),  %xmm14, %xmm14
        vsubsd  -112(%rbp), %xmm14, %xmm14      /* numerator */
        vmulsd  %xmm8, %xmm7, %xmm15    /* rhoR*NR */
        vmulsd  %xmm1, %xmm0, %xmm3     /* rhoL*NL */
        vsubsd  %xmm3, %xmm15, %xmm15   /* denominator */
        vdivsd  %xmm15, %xmm14, %xmm14  /* qstar */
        vmovsd  %xmm14, -176(%rbp)

        /* ---------------- p* = rhoL*NL*(q*-uL) + pL ---------------- */
        vsubsd  %xmm2, %xmm14, %xmm3
        vmulsd  %xmm1, %xmm3,  %xmm3
        vmulsd  %xmm0, %xmm3,  %xmm3
        vaddsd  -64(%rbp), %xmm3, %xmm3 /* pstar */
        vmovsd  %xmm3, -184(%rbp)

        /* ---------------- HLLE or HLLC? ---------------- */
        cmpq    $0, -16(%rbp)
        je      .Lhllc
        cmpq    $0, (%r14,%rbx,8)       /* shock of cell f-1 */
        jne     .Lhlle
        cmpq    $0, 8(%r14,%rbx,8)      /* shock of cell f   */
        jne     .Lhlle

/* ========================== HLLC ========================== */
.Lhllc:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  -128(%rbp), %xmm6       /* SL */
        vcomisd %xmm0, %xmm6
        jae     .Lstate_L               /* SL >= 0 -> F_L */

        vmovsd  -176(%rbp), %xmm14      /* qstar */
        vcomisd %xmm0, %xmm14
        jae     .Lstar_L                /* qstar >= 0 -> F_L + SL(U*_L-U_L) */

        vmovsd  -136(%rbp), %xmm13      /* SR */
        vcomisd %xmm0, %xmm13
        jae     .Lstar_R                /* SR >= 0 -> F_R + SR(U*_R-U_R) */
        jmp     .Lstate_R               /* else F_R */

.Lstate_L:
        xor     %r11d, %r11d
        jmp     .Lflux_F
.Lstate_R:
        mov     $1, %r11d
        jmp     .Lflux_F
.Lstar_L:
        xor     %r11d, %r11d
        jmp     .Lflux_star
.Lstar_R:
        mov     $1, %r11d
        jmp     .Lflux_star

/* ---------------- plain physical flux F_s ----------------
 * r11 = 0 : left state, r11 = 1 : right state
 */
.Lflux_F:
        lea     -32(%rbp), %rax
        lea     -144(%rbp), %rcx
        test    %r11d, %r11d
        je      1f
        lea     -80(%rbp), %rax
        lea     -152(%rbp), %rcx
1:
        vmovsd  0(%rax),   %xmm1        /* rho */
        vmovsd  -8(%rax),  %xmm2        /* u   */
        vmovsd  -16(%rax), %xmm3        /* v   */
        vmovsd  -24(%rax), %xmm4        /* w   */
        vmovsd  -32(%rax), %xmm5        /* p   */
        vmovsd  (%rcx),    %xmm0        /* E   */

        vmulsd  %xmm2, %xmm1, %xmm6     /* m = rho*u */
        vmovsd  %xmm6, 0(%r10)
        vmulsd  %xmm2, %xmm6, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7     /* m*u + p */
        vmovsd  %xmm7, 8(%r10)
        vmulsd  %xmm3, %xmm6, %xmm7
        vmovsd  %xmm7, 16(%r10)
        vmulsd  %xmm4, %xmm6, %xmm7
        vmovsd  %xmm7, 24(%r10)
        vaddsd  %xmm5, %xmm0, %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7     /* (E+p)*u */
        vmovsd  %xmm7, 32(%r10)
        jmp     .Lnext

/* ---------------- F_s + S_s * (U*_s - U_s) ---------------- */
.Lflux_star:
        lea     -32(%rbp),  %rax        /* primitives base */
        lea     -144(%rbp), %rcx        /* E */
        lea     -128(%rbp), %rdx        /* S */
        lea     -160(%rbp), %rsi        /* N */
        test    %r11d, %r11d
        je      1f
        lea     -80(%rbp),  %rax
        lea     -152(%rbp), %rcx
        lea     -136(%rbp), %rdx
        lea     -168(%rbp), %rsi
1:
        vmovsd  0(%rax),   %xmm1        /* rho */
        vmovsd  -8(%rax),  %xmm2        /* u   */
        vmovsd  -16(%rax), %xmm3        /* v   */
        vmovsd  -24(%rax), %xmm4        /* w   */
        vmovsd  -32(%rax), %xmm5        /* p   */
        vmovsd  (%rcx),    %xmm0        /* E   */
        vmovsd  (%rdx),    %xmm6        /* S   */
        vmovsd  (%rsi),    %xmm7        /* N   */
        vmovsd  -176(%rbp), %xmm14      /* qstar */
        vmovsd  -184(%rbp), %xmm15      /* pstar */

        vsubsd  %xmm14, %xmm6, %xmm8    /* D = S - qstar */
        vmulsd  %xmm7,  %xmm1, %xmm9
        vdivsd  %xmm8,  %xmm9, %xmm9    /* k = rho*N/D */
        vmulsd  %xmm2,  %xmm1, %xmm10   /* m = rho*u */

        /* mass */
        vsubsd  %xmm1,  %xmm9,  %xmm11  /* k - rho */
        vmulsd  %xmm6,  %xmm11, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vmovsd  %xmm11, 0(%r10)

        /* x-momentum */
        vmulsd  %xmm2,  %xmm10, %xmm11
        vaddsd  %xmm5,  %xmm11, %xmm11  /* F = m*u + p */
        vmulsd  %xmm14, %xmm9,  %xmm12  /* k*qstar */
        vsubsd  %xmm10, %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, 8(%r10)

        /* y-momentum */
        vmulsd  %xmm3,  %xmm10, %xmm11  /* m*v */
        vmulsd  %xmm3,  %xmm9,  %xmm12  /* k*v */
        vmulsd  %xmm3,  %xmm1,  %xmm13  /* rho*v */
        vsubsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, 16(%r10)

        /* z-momentum */
        vmulsd  %xmm4,  %xmm10, %xmm11
        vmulsd  %xmm4,  %xmm9,  %xmm12
        vmulsd  %xmm4,  %xmm1,  %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, 24(%r10)

        /* energy */
        vaddsd  %xmm5,  %xmm0,  %xmm11
        vmulsd  %xmm2,  %xmm11, %xmm11  /* F = (E+p)*u */
        vmulsd  %xmm7,  %xmm0,  %xmm12  /* E*N */
        vmulsd  %xmm14, %xmm15, %xmm13  /* pstar*qstar */
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm2,  %xmm5,  %xmm13  /* p*u */
        vsubsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12  /* U*_4 */
        vsubsd  %xmm0,  %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, 32(%r10)
        jmp     .Lnext

/* ========================== HLLE ========================== */
.Lhlle:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  -128(%rbp), %xmm6       /* SL */
        vcomisd %xmm0, %xmm6
        ja      .Lstate_L               /* SL > 0 -> F_L */
        vmovsd  -136(%rbp), %xmm13      /* SR */
        vcomisd %xmm0, %xmm13
        jb      .Lstate_R               /* SR < 0 -> F_R */

        /* (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
        vmovsd  -128(%rbp), %xmm6       /* SL */
        vmovsd  -136(%rbp), %xmm7       /* SR */
        vsubsd  %xmm6, %xmm7, %xmm8     /* SR - SL */
        vmulsd  %xmm6, %xmm7, %xmm9     /* SR*SL */

        vmovsd  -32(%rbp),  %xmm1       /* rhoL */
        vmovsd  -40(%rbp),  %xmm2       /* uL   */
        vmovsd  -64(%rbp),  %xmm5       /* pL   */
        vmovsd  -144(%rbp), %xmm0       /* EL   */
        vmovsd  -80(%rbp),  %xmm10      /* rhoR */
        vmovsd  -88(%rbp),  %xmm11      /* uR   */
        vmovsd  -112(%rbp), %xmm14      /* pR   */
        vmovsd  -152(%rbp), %xmm15      /* ER   */

        vmulsd  %xmm2,  %xmm1,  %xmm3   /* mL = rhoL*uL */
        vmulsd  %xmm11, %xmm10, %xmm4   /* mR = rhoR*uR */

        /* mass:  F = m,  U = rho */
        vmulsd  %xmm7,  %xmm3,  %xmm12
        vmulsd  %xmm6,  %xmm4,  %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vsubsd  %xmm1,  %xmm10, %xmm13
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12
        vmovsd  %xmm12, 0(%r10)

        /* x-momentum: F = m*u + p,  U = m */
        vmulsd  %xmm2,  %xmm3,  %xmm12
        vaddsd  %xmm5,  %xmm12, %xmm12
        vmulsd  %xmm11, %xmm4,  %xmm13
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm7,  %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm13, %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vsubsd  %xmm3,  %xmm4,  %xmm13
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12
        vmovsd  %xmm12, 8(%r10)

        /* y-momentum: F = m*v,  U = rho*v */
        vmovsd  -48(%rbp), %xmm2        /* vL */
        vmovsd  -96(%rbp), %xmm11       /* vR */
        vmulsd  %xmm2,  %xmm3,  %xmm12
        vmulsd  %xmm11, %xmm4,  %xmm13
        vmulsd  %xmm7,  %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm13, %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm11, %xmm10, %xmm13
        vmulsd  %xmm2,  %xmm1,  %xmm5
        vsubsd  %xmm5,  %xmm13, %xmm13
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12
        vmovsd  %xmm12, 16(%r10)

        /* z-momentum: F = m*w,  U = rho*w */
        vmovsd  -56(%rbp),  %xmm2       /* wL */
        vmovsd  -104(%rbp), %xmm11      /* wR */
        vmulsd  %xmm2,  %xmm3,  %xmm12
        vmulsd  %xmm11, %xmm4,  %xmm13
        vmulsd  %xmm7,  %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm13, %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm11, %xmm10, %xmm13
        vmulsd  %xmm2,  %xmm1,  %xmm5
        vsubsd  %xmm5,  %xmm13, %xmm13
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12
        vmovsd  %xmm12, 24(%r10)

        /* energy: F = (E+p)*u,  U = E */
        vmovsd  -64(%rbp), %xmm5        /* pL */
        vmovsd  -40(%rbp), %xmm2        /* uL */
        vmovsd  -88(%rbp), %xmm11       /* uR */
        vaddsd  %xmm5,  %xmm0,  %xmm12
        vmulsd  %xmm2,  %xmm12, %xmm12
        vaddsd  %xmm14, %xmm15, %xmm13
        vmulsd  %xmm11, %xmm13, %xmm13
        vmulsd  %xmm7,  %xmm12, %xmm12
        vmulsd  %xmm6,  %xmm13, %xmm13
        vsubsd  %xmm13, %xmm12, %xmm12
        vsubsd  %xmm0,  %xmm15, %xmm13
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  %xmm8,  %xmm12, %xmm12
        vmovsd  %xmm12, 32(%r10)
        jmp     .Lnext

/* ========================== zero flux ========================== */
.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r10)
        vmovsd  %xmm0, 8(%r10)
        vmovsd  %xmm0, 16(%r10)
        vmovsd  %xmm0, 24(%r10)
        vmovsd  %xmm0, 32(%r10)

.Lnext:
        inc     %rbx
        cmp     -8(%rbp), %rbx
        jle     .Lface_loop

        mov     %rbp, %rsp
        pop     %rbp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
