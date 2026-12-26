/* spark_riemann: HLLC/HLLE Riemann solver
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 */

    .text
    .globl spark_riemann
    .type  spark_riemann, @function

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* xmm15 = tiny */
    movapd  %xmm0, %xmm15

    /* r10 = face index f, loop 0..n inclusive */
    xor     %r10, %r10

    /* r11 = qp base for cell -1  => qp + 7*0*8 = qp  (cell f-1 -> index f) */
    /* L state pointer for face f: qp + 7*8*f        = rdx + 56*f */
    /* R state pointer for face f: qm + 7*8*(f+1)    = rsi + 56*f + 56 */
    /* shock[f]  -> cell f-1 : rcx + 8*f */
    /* shock[f+1]-> cell f   : rcx + 8*f + 8 */
    /* flux out  : r9 + 40*f */

.Lface_loop:
    cmp     %rdi, %r10
    jg      .Ldone

    mov     %r10, %rax
    imul    $56, %rax, %rax
    lea     (%rdx,%rax), %r12          /* r12 = L ptr */
    lea     56(%rsi,%rax), %r13        /* r13 = R ptr */

    mov     %r10, %rax
    imul    $40, %rax, %rax
    lea     (%r9,%rax), %r14           /* r14 = flux out ptr */

    /* ---- load states ---- */
    /* L: rho=xmm0 u=xmm1 v=xmm2 w=xmm3 p=xmm4 g=(temp) re=xmm5 */
    movsd   0(%r12), %xmm0             /* rhoL */
    movsd   8(%r12), %xmm1             /* uL */
    movsd   16(%r12), %xmm2            /* vL */
    movsd   24(%r12), %xmm3            /* wL */
    movsd   32(%r12), %xmm4            /* pL */
    movsd   48(%r12), %xmm5            /* reL */

    movsd   0(%r13), %xmm6             /* rhoR */
    movsd   8(%r13), %xmm7             /* uR */
    movsd   16(%r13), %xmm8            /* vR */
    movsd   24(%r13), %xmm9            /* wR */
    movsd   32(%r13), %xmm10           /* pR */
    movsd   48(%r13), %xmm11           /* reR */

    /* ---- tiny check: any of rhoL,rhoR,pL,pR in (0,tiny) ---- */
    xorpd   %xmm12, %xmm12

    /* helper macro inline: check x>0 && x<tiny */
    movapd  %xmm0, %xmm13
    cmpltsd %xmm15, %xmm13             /* rhoL < tiny */
    movapd  %xmm0, %xmm14
    cmpltsd %xmm12, %xmm14             /* rhoL < 0 ... we need >0 */
    /* Build: (x < tiny) && (x > 0) */
    movapd  %xmm12, %xmm14
    cmpltsd %xmm0, %xmm14              /* 0 < rhoL */
    andpd   %xmm14, %xmm13
    movmskpd %xmm13, %eax
    test    $1, %eax
    jnz     .Lzero_flux

    movapd  %xmm6, %xmm13
    cmpltsd %xmm15, %xmm13
    movapd  %xmm12, %xmm14
    cmpltsd %xmm6, %xmm14
    andpd   %xmm14, %xmm13
    movmskpd %xmm13, %eax
    test    $1, %eax
    jnz     .Lzero_flux

    movapd  %xmm4, %xmm13
    cmpltsd %xmm15, %xmm13
    movapd  %xmm12, %xmm14
    cmpltsd %xmm4, %xmm14
    andpd   %xmm14, %xmm13
    movmskpd %xmm13, %eax
    test    $1, %eax
    jnz     .Lzero_flux

    movapd  %xmm10, %xmm13
    cmpltsd %xmm15, %xmm13
    movapd  %xmm12, %xmm14
    cmpltsd %xmm10, %xmm14
    andpd   %xmm14, %xmm13
    movmskpd %xmm13, %eax
    test    $1, %eax
    jnz     .Lzero_flux

    jmp     .Lcompute

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    inc     %r10
    jmp     .Lface_loop

.Lcompute:
    /* Spill the primitive states to a stack frame for easy addressing.
       Layout at -X(%rbp): we use a local area via rsp.
       We'll build a scratch area of 512 bytes below rsp.             */

    /* Use red-zone-free explicit frame: allocate once outside loop would be
       better, but keep it simple: sub here, add before loop back.    */
    sub     $640, %rsp

    /* Stack scratch offsets (relative to %rsp):
         0   rhoL   8   uL   16  vL   24  wL   32  pL   40  gL  48 reL
         56  rhoR  64   uR   72  vR   80  wR   88  pR   96  gR 104 reR
         112 cL   120 cR   128 SL  136 SR
         144..183  UL[5]
         184..223  UR[5]
         224..263  FL[5]
         264..303  FR[5]
         304 EL   312 ER
         320 qs   328 ps
         336..375 Us[5]
         384..423 F[5]
    */

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 48(%rsp)
    movsd   40(%r12), %xmm13
    movsd   %xmm13, 40(%rsp)           /* gammaL */

    movsd   %xmm6, 56(%rsp)
    movsd   %xmm7, 64(%rsp)
    movsd   %xmm8, 72(%rsp)
    movsd   %xmm9, 80(%rsp)
    movsd   %xmm10, 88(%rsp)
    movsd   %xmm11, 104(%rsp)
    movsd   40(%r13), %xmm13
    movsd   %xmm13, 96(%rsp)           /* gammaR */

    /* ---- sound speeds ---- */
    movsd   40(%rsp), %xmm13           /* gL */
    mulsd   32(%rsp), %xmm13           /* gL*pL */
    divsd   0(%rsp), %xmm13            /* /rhoL */
    sqrtsd  %xmm13, %xmm13
    movsd   %xmm13, 112(%rsp)          /* cL */

    movsd   96(%rsp), %xmm14
    mulsd   88(%rsp), %xmm14
    divsd   56(%rsp), %xmm14
    sqrtsd  %xmm14, %xmm14
    movsd   %xmm14, 120(%rsp)          /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   8(%rsp), %xmm0
    subsd   %xmm13, %xmm0
    movsd   64(%rsp), %xmm1
    subsd   %xmm14, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)           /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   8(%rsp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   64(%rsp), %xmm1
    addsd   %xmm14, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)           /* SR */

    /* ---- E, U, F for L ---- */
    movsd   8(%rsp), %xmm0             /* uL */
    movapd  %xmm0, %xmm1
    mulsd   %xmm1, %xmm1               /* uL^2 */
    movsd   16(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1               /* u^2+v^2+w^2 */
    mulsd   0(%rsp), %xmm1             /* rho*(..) */
    mulsd   .LChalf(%rip), %xmm1
    addsd   48(%rsp), %xmm1            /* EL */
    movsd   %xmm1, 304(%rsp)

    /* UL */
    movsd   0(%rsp), %xmm2             /* rhoL */
    movsd   %xmm2, 144(%rsp)
    movapd  %xmm2, %xmm3
    mulsd   %xmm0, %xmm3               /* rho*u */
    movsd   %xmm3, 152(%rsp)
    movapd  %xmm2, %xmm4
    mulsd   16(%rsp), %xmm4
    movsd   %xmm4, 160(%rsp)
    movapd  %xmm2, %xmm5
    mulsd   24(%rsp), %xmm5
    movsd   %xmm5, 168(%rsp)
    movsd   %xmm1, 176(%rsp)           /* EL */

    /* FL */
    movsd   %xmm3, 224(%rsp)           /* rho*u */
    movapd  %xmm3, %xmm6
    mulsd   %xmm0, %xmm6               /* rho*u*u */
    addsd   32(%rsp), %xmm6            /* + p */
    movsd   %xmm6, 232(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   16(%rsp), %xmm6            /* rho*u*v */
    movsd   %xmm6, 240(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   24(%rsp), %xmm6            /* rho*u*w */
    movsd   %xmm6, 248(%rsp)
    movapd  %xmm1, %xmm6
    addsd   32(%rsp), %xmm6            /* E+p */
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, 256(%rsp)

    /* ---- E, U, F for R ---- */
    movsd   64(%rsp), %xmm0            /* uR */
    movapd  %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rsp), %xmm1
    mulsd   .LChalf(%rip), %xmm1
    addsd   104(%rsp), %xmm1           /* ER */
    movsd   %xmm1, 312(%rsp)

    movsd   56(%rsp), %xmm2            /* rhoR */
    movsd   %xmm2, 184(%rsp)
    movapd  %xmm2, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, 192(%rsp)
    movapd  %xmm2, %xmm4
    mulsd   72(%rsp), %xmm4
    movsd   %xmm4, 200(%rsp)
    movapd  %xmm2, %xmm5
    mulsd   80(%rsp), %xmm5
    movsd   %xmm5, 208(%rsp)
    movsd   %xmm1, 216(%rsp)

    movsd   %xmm3, 264(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm0, %xmm6
    addsd   88(%rsp), %xmm6
    movsd   %xmm6, 272(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   72(%rsp), %xmm6
    movsd   %xmm6, 280(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   80(%rsp), %xmm6
    movsd   %xmm6, 288(%rsp)
    movapd  %xmm1, %xmm6
    addsd   88(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, 296(%rsp)

    /* ---- choose HLLE or HLLC ---- */
    test    %r8, %r8
    jz      .Lhllc
    mov     %r10, %rax
    mov     (%rcx,%rax,8), %rbx        /* shock[f] = cell f-1 */
    test    %rbx, %rbx
    jnz     .Lhlle
    mov     8(%rcx,%rax,8), %rbx       /* shock[f+1] = cell f */
    test    %rbx, %rbx
    jnz     .Lhlle

/* =================== HLLC =================== */
.Lhllc:
    /* if SL >= 0: F = FL */
    xorpd   %xmm12, %xmm12
    movsd   128(%rsp), %xmm0           /* SL */
    comisd  %xmm12, %xmm0              /* SL vs 0 */
    jae     .Luse_FL

    /* qs numerator/denominator */
    /* num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd   136(%rsp), %xmm1           /* SR */
    subsd   64(%rsp), %xmm1            /* SR-uR */
    movsd   128(%rsp), %xmm2           /* SL */
    subsd   8(%rsp), %xmm2             /* SL-uL */

    movsd   56(%rsp), %xmm3            /* rhoR */
    mulsd   64(%rsp), %xmm3            /* rhoR*uR */
    mulsd   %xmm1, %xmm3               /* *(SR-uR) */

    movsd   0(%rsp), %xmm4             /* rhoL */
    mulsd   8(%rsp), %xmm4             /* rhoL*uL */
    mulsd   %xmm2, %xmm4               /* *(SL-uL) */

    subsd   %xmm4, %xmm3
    addsd   32(%rsp), %xmm3            /* + pL */
    subsd   88(%rsp), %xmm3            /* - pR */

    /* den = rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd   56(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   0(%rsp), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5

    divsd   %xmm5, %xmm3               /* qs */
    movsd   %xmm3, 320(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   0(%rsp), %xmm7
    mulsd   %xmm2, %xmm7               /* rhoL*(SL-uL) */
    movapd  %xmm3, %xmm8
    subsd   8(%rsp), %xmm8             /* qs-uL */
    mulsd   %xmm8, %xmm7
    addsd   32(%rsp), %xmm7
    movsd   %xmm7, 328(%rsp)           /* ps */

    /* select side */
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm3              /* qs vs 0 */
    jae     .Lhllc_left
    movsd   136(%rsp), %xmm0           /* SR */
    comisd  %xmm12, %xmm0
    jae     .Lhllc_right
    jmp     .Luse_FR

.Lhllc_left:
    /* K = L: base offsets  U=144 F=224 E=304, prim base 0, S = SL(128) */
    lea     144(%rsp), %r15            /* UK */
    lea     224(%rsp), %rbx            /* FK */
    xor     %rax, %rax                 /* prim base offset = 0 */
    movsd   128(%rsp), %xmm9           /* S = SL */
    movsd   304(%rsp), %xmm10          /* EK */
    jmp     .Lhllc_star

.Lhllc_right:
    lea     184(%rsp), %r15
    lea     264(%rsp), %rbx
    mov     $56, %rax                  /* prim base offset */
    movsd   136(%rsp), %xmm9           /* S = SR */
    movsd   312(%rsp), %xmm10          /* EK */

.Lhllc_star:
    /* rhoK = (rsp+rax+0), uK = +8, vK=+16, wK=+24, pK=+32 */
    lea     (%rsp,%rax), %r12          /* prim ptr for side K */

    movsd   320(%rsp), %xmm3           /* qs */
    movapd  %xmm9, %xmm11
    subsd   %xmm3, %xmm11              /* d = S - qs */

    movapd  %xmm9, %xmm0
    subsd   8(%r12), %xmm0             /* S - uK */
    movapd  %xmm0, %xmm1
    divsd   %xmm11, %xmm1              /* (S-uK)/d  = t */

    /* Us0 = rhoK * t */
    movsd   0(%r12), %xmm2
    mulsd   %xmm1, %xmm2               /* rhoK*t */
    movsd   %xmm2, 336(%rsp)
    /* Us1 = rhoK*t*qs */
    movapd  %xmm2, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 344(%rsp)
    /* Us2 = rhoK*vK*t */
    movsd   0(%r12), %xmm4
    mulsd   16(%r12), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, 352(%rsp)
    /* Us3 = rhoK*wK*t */
    movsd   0(%r12), %xmm4
    mulsd   24(%r12), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, 360(%rsp)
    /* Us4 = EK*t + (ps*qs - pK*uK)/d */
    movapd  %xmm10, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   328(%rsp), %xmm5           /* ps */
    mulsd   %xmm3, %xmm5               /* ps*qs */
    movsd   32(%r12), %xmm6
    mulsd   8(%r12), %xmm6             /* pK*uK */
    subsd   %xmm6, %xmm5
    divsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 368(%rsp)

    /* F = FK + S*(Us - UK) */
    xor     %rax, %rax
.Lhllc_comb:
    movsd   336(%rsp,%rax,8), %xmm0
    subsd   (%r15,%rax,8), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   (%rbx,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lhllc_comb
    jmp     .Lnext_face

/* =================== HLLE =================== */
.Lhlle:
    xorpd   %xmm12, %xmm12
    movsd   128(%rsp), %xmm0           /* SL */
    comisd  %xmm12, %xmm0
    ja      .Luse_FL                   /* SL > 0 */
    movsd   136(%rsp), %xmm0           /* SR */
    comisd  %xmm12, %xmm0
    jb      .Luse_FR                   /* SR < 0 */

    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   128(%rsp), %xmm9           /* SL */
    movsd   136(%rsp), %xmm10          /* SR */
    movapd  %xmm10, %xmm11
    subsd   %xmm9, %xmm11              /* SR-SL */
    movapd  %xmm10, %xmm12
    mulsd   %xmm9, %xmm12              /* SR*SL */

    xor     %rax, %rax
.Lhlle_comb:
    movsd   224(%rsp,%rax,8), %xmm0    /* FL */
    mulsd   %xmm10, %xmm0              /* SR*FL */
    movsd   264(%rsp,%rax,8), %xmm1    /* FR */
    mulsd   %xmm9, %xmm1               /* SL*FR */
    subsd   %xmm1, %xmm0
    movsd   184(%rsp,%rax,8), %xmm2    /* UR */
    subsd   144(%rsp,%rax,8), %xmm2    /* UR-UL */
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lhlle_comb
    jmp     .Lnext_face

/* =================== common tails =================== */
.Luse_FL:
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext_face

.Luse_FR:
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext_face

.Lnext_face:
    add     $640, %rsp
    inc     %r10
    jmp     .Lface_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align 16
.LChalf:
    .quad   0x3fe0000000000000        /* 0.5 */

    .section .note.GNU-stack,"",@progbits
