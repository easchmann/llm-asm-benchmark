/* spark_riemann: HLLC/HLLE Riemann solver, x86-64 SysV, SSE2
 *
 *   void spark_riemann(long n, const double *qm, const double *qp,
 *                      const long *shock, long hybrid, double tiny,
 *                      double *flux)
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * Stack frame (rsp relative), two "side blocks" of 128 bytes:
 *
 *   left  block base   0:   0.. 32  physical flux    (5 doubles)
 *                          40.. 72  conserved vector (5 doubles)
 *                          80       rho
 *                          88       u
 *                          96       p
 *                         104       v
 *                         112       w
 *                         120       E
 *   right block base 128:  same layout, +128
 *
 *   256  tiny
 *   264  SL
 *   272  SR
 */

    .text

/* ---- check "0 < x < tiny" ; xmm1 must be 0.0, xmm15 must be tiny ---- */
.macro CHKTINY off, base
    movsd   \off(\base), %xmm0
    comisd  %xmm1, %xmm0            /* x ? 0 */
    jbe     9f                      /* not > 0 -> ignore */
    comisd  %xmm15, %xmm0           /* x ? tiny */
    jb      .Lzero                  /* 0 < x < tiny -> zero flux */
9:
.endm

/* ---- load one side's primitive state from \base, build derived data ----
 *      results are stored into the side block at offset \B
 *      on exit: xmm1 = u, xmm7 = sound speed
 */
.macro STATE base, B
    movsd   0(\base), %xmm0             /* rho */
    movsd   8(\base), %xmm1             /* u   */
    movsd   16(\base), %xmm2            /* v   */
    movsd   24(\base), %xmm3            /* w   */
    movsd   32(\base), %xmm4            /* p   */
    movsd   40(\base), %xmm5            /* gamma */
    movsd   48(\base), %xmm6            /* eint per volume */

    /* sound speed = sqrt(gamma*p/rho) */
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7

    /* E = 0.5*rho*(u^2+v^2+w^2) + eint */
    movapd  %xmm1, %xmm8
    mulsd   %xmm8, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    addsd   %xmm6, %xmm8                /* E */

    /* scalars */
    movsd   %xmm0, (80+\B)(%rsp)
    movsd   %xmm1, (88+\B)(%rsp)
    movsd   %xmm4, (96+\B)(%rsp)
    movsd   %xmm2, (104+\B)(%rsp)
    movsd   %xmm3, (112+\B)(%rsp)
    movsd   %xmm8, (120+\B)(%rsp)

    /* conserved vector */
    movsd   %xmm0, (40+\B)(%rsp)        /* rho */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9                /* rho*u */
    movsd   %xmm9, (48+\B)(%rsp)
    movsd   %xmm9, (0+\B)(%rsp)         /* flux[0] = rho*u */
    movapd  %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, (56+\B)(%rsp)       /* rho*v */
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, (64+\B)(%rsp)       /* rho*w */
    movsd   %xmm8, (72+\B)(%rsp)        /* E */

    /* physical flux */
    movapd  %xmm9, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm4, %xmm10               /* rho*u*u + p */
    movsd   %xmm10, (8+\B)(%rsp)
    movapd  %xmm9, %xmm10
    mulsd   %xmm2, %xmm10               /* rho*u*v */
    movsd   %xmm10, (16+\B)(%rsp)
    movapd  %xmm9, %xmm10
    mulsd   %xmm3, %xmm10               /* rho*u*w */
    movsd   %xmm10, (24+\B)(%rsp)
    movapd  %xmm8, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm1, %xmm10               /* (E+p)*u */
    movsd   %xmm10, (32+\B)(%rsp)
.endm

    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    push    %rbx
    sub     $320, %rsp

    movsd   %xmm0, 256(%rsp)            /* tiny */
    mov     %rdi, %r10                  /* n */
    xor     %ebx, %ebx                  /* f = 0 */

.Lloop:
    /* pointers:  left state  = qp + 56*f
     *            right state = qm + 56*(f+1)
     *            output      = flux + 40*f
     */
    mov     %rbx, %rax
    imul    $56, %rax, %rax
    lea     56(%rsi,%rax), %rdi         /* right state ptr */
    add     %rdx, %rax                  /* left state ptr  */

    lea     0(,%rbx,8), %r11
    lea     (%r11,%r11,4), %r11         /* 40*f */
    add     %r9, %r11                   /* out ptr */

    /* ---- positivity / tiny test ---- */
    xorpd   %xmm1, %xmm1
    movsd   256(%rsp), %xmm15
    CHKTINY 0, %rax                     /* rhoL */
    CHKTINY 32, %rax                    /* pL   */
    CHKTINY 0, %rdi                     /* rhoR */
    CHKTINY 32, %rdi                    /* pR   */

    /* ---- left side ---- */
    STATE   %rax, 0
    movapd  %xmm1, %xmm13
    subsd   %xmm7, %xmm13               /* uL - aL */
    movapd  %xmm1, %xmm14
    addsd   %xmm7, %xmm14               /* uL + aL */

    /* ---- right side ---- */
    STATE   %rdi, 128
    movapd  %xmm1, %xmm11
    subsd   %xmm7, %xmm11               /* uR - aR */
    movapd  %xmm1, %xmm12
    addsd   %xmm7, %xmm12               /* uR + aR */

    minsd   %xmm13, %xmm11              /* SL */
    maxsd   %xmm14, %xmm12              /* SR */
    movsd   %xmm11, 264(%rsp)
    movsd   %xmm12, 272(%rsp)

    /* ---- select solver ---- */
    test    %r8, %r8
    jz      .Lhllc
    mov     (%rcx,%rbx,8), %rax         /* shock[f]   (cell f-1) */
    or      8(%rcx,%rbx,8), %rax        /* shock[f+1] (cell f)   */
    jz      .Lhllc

/* ---------------- HLLE ---------------- */
    movsd   264(%rsp), %xmm13           /* SL */
    movsd   272(%rsp), %xmm14           /* SR */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm13
    ja      .Lout_left                  /* SL > 0 */
    comisd  %xmm0, %xmm14
    jb      .Lout_right                 /* SR < 0 */

    movapd  %xmm14, %xmm15
    subsd   %xmm13, %xmm15              /* SR - SL */
    movapd  %xmm14, %xmm12
    mulsd   %xmm13, %xmm12              /* SR * SL */
    xor     %eax, %eax
.Lhl_loop:
    movsd   (%rsp,%rax), %xmm0          /* fL */
    mulsd   %xmm14, %xmm0               /* SR*fL */
    movsd   128(%rsp,%rax), %xmm1       /* fR */
    mulsd   %xmm13, %xmm1               /* SL*fR */
    subsd   %xmm1, %xmm0
    movsd   168(%rsp,%rax), %xmm2       /* cR */
    subsd   40(%rsp,%rax), %xmm2        /* cR - cL */
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     .Lhl_loop
    jmp     .Lnext

/* ---------------- HLLC ---------------- */
.Lhllc:
    movsd   264(%rsp), %xmm13           /* SL */
    movsd   272(%rsp), %xmm14           /* SR */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm13
    jae     .Lout_left                  /* SL >= 0 */

    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
     *      / (rhoR*(SR-uR) - rhoL*(SL-uL))                */
    movsd   208(%rsp), %xmm1            /* rhoR */
    movsd   216(%rsp), %xmm2            /* uR   */
    movapd  %xmm14, %xmm3
    subsd   %xmm2, %xmm3                /* SR-uR */
    mulsd   %xmm3, %xmm1                /* rhoR*(SR-uR) */
    movapd  %xmm1, %xmm4
    mulsd   %xmm2, %xmm4                /* rhoR*uR*(SR-uR) */

    movsd   80(%rsp), %xmm5             /* rhoL */
    movsd   88(%rsp), %xmm6             /* uL   */
    movapd  %xmm13, %xmm7
    subsd   %xmm6, %xmm7                /* SL-uL */
    mulsd   %xmm7, %xmm5                /* rhoL*(SL-uL) */
    movapd  %xmm5, %xmm8
    mulsd   %xmm6, %xmm8                /* rhoL*uL*(SL-uL) */

    subsd   %xmm8, %xmm4
    addsd   96(%rsp), %xmm4             /* + pL */
    subsd   224(%rsp), %xmm4            /* - pR */
    subsd   %xmm5, %xmm1                /* denominator */
    divsd   %xmm1, %xmm4                /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movapd  %xmm4, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    addsd   96(%rsp), %xmm9             /* ps */

    movapd  %xmm4, %xmm5                /* qs */
    movapd  %xmm9, %xmm11               /* ps */

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm5
    jb      .Lqs_neg
    xor     %edi, %edi                  /* left block */
    movapd  %xmm13, %xmm0               /* S = SL */
    jmp     .Lstar
.Lqs_neg:
    comisd  %xmm0, %xmm14
    jb      .Lout_right                 /* SR < 0 */
    mov     $128, %edi                  /* right block */
    movapd  %xmm14, %xmm0               /* S = SR */

/* star state: rdi = side base, xmm0 = S, xmm5 = qs, xmm11 = ps */
.Lstar:
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6                /* S - qs */
    movapd  %xmm0, %xmm7
    subsd   88(%rsp,%rdi), %xmm7        /* S - u  */
    divsd   %xmm6, %xmm7                /* r */

    movsd   80(%rsp,%rdi), %xmm8
    mulsd   %xmm7, %xmm8                /* star0 = rho*r */
    movapd  %xmm8, %xmm9
    mulsd   %xmm5, %xmm9                /* star1 = rho*r*qs */
    movsd   104(%rsp,%rdi), %xmm10
    mulsd   %xmm8, %xmm10               /* star2 = rho*v*r */
    movsd   112(%rsp,%rdi), %xmm12
    mulsd   %xmm8, %xmm12               /* star3 = rho*w*r */

    movsd   120(%rsp,%rdi), %xmm13
    mulsd   %xmm7, %xmm13               /* E*r */
    movapd  %xmm11, %xmm14
    mulsd   %xmm5, %xmm14               /* ps*qs */
    movsd   96(%rsp,%rdi), %xmm15
    mulsd   88(%rsp,%rdi), %xmm15       /* p*u */
    subsd   %xmm15, %xmm14
    divsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm13              /* star4 */

    /* out = f + S*(star - c) */
    subsd   40(%rsp,%rdi), %xmm8
    mulsd   %xmm0, %xmm8
    addsd   0(%rsp,%rdi), %xmm8
    movsd   %xmm8, 0(%r11)

    subsd   48(%rsp,%rdi), %xmm9
    mulsd   %xmm0, %xmm9
    addsd   8(%rsp,%rdi), %xmm9
    movsd   %xmm9, 8(%r11)

    subsd   56(%rsp,%rdi), %xmm10
    mulsd   %xmm0, %xmm10
    addsd   16(%rsp,%rdi), %xmm10
    movsd   %xmm10, 16(%r11)

    subsd   64(%rsp,%rdi), %xmm12
    mulsd   %xmm0, %xmm12
    addsd   24(%rsp,%rdi), %xmm12
    movsd   %xmm12, 24(%r11)

    subsd   72(%rsp,%rdi), %xmm13
    mulsd   %xmm0, %xmm13
    addsd   32(%rsp,%rdi), %xmm13
    movsd   %xmm13, 32(%r11)
    jmp     .Lnext

.Lout_left:
    movupd  0(%rsp), %xmm0
    movupd  %xmm0, 0(%r11)
    movupd  16(%rsp), %xmm0
    movupd  %xmm0, 16(%r11)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lout_right:
    movupd  128(%rsp), %xmm0
    movupd  %xmm0, 0(%r11)
    movupd  144(%rsp), %xmm0
    movupd  %xmm0, 16(%r11)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, 0(%r11)
    movupd  %xmm0, 16(%r11)
    movsd   %xmm0, 32(%r11)

.Lnext:
    inc     %rbx
    cmp     %r10, %rbx
    jle     .Lloop

    add     $320, %rsp
    pop     %rbx
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align  8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
