/* spark_riemann -- CPU Riemann flux kernel, x86-64 System V, GNU as (AT&T). */
    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
/* args: rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $216, %rsp          /* UL:0..39 UR:40..79 FL:80..119 FR:120..159 US:160..199 */

    mov     %rdi, %r15
    inc     %r15                /* loop counter = n+1 faces */
    mov     %rdx, %rbx          /* L state ptr = qp + 7*f */
    mov     %rsi, %r12
    add     $56, %r12           /* R state ptr = qm + 7*(f+1) */
    mov     %r9,  %rbp          /* F flux ptr = flux + 5*f */
    mov     %rcx, %r13          /* shock ptr = shock + f */
    mov     %r8,  %r14          /* hybrid */
    movsd   %xmm0, %xmm15       /* tiny */
    pxor    %xmm14, %xmm14      /* 0.0 */
    movsd   .Lhalf(%rip), %xmm13 /* 0.5 */

.Lloop:
    movsd   (%rbx),  %xmm0      /* rL */
    movsd   (%r12),  %xmm1      /* rR */
    movsd   32(%rbx), %xmm2     /* pL */
    movsd   32(%r12), %xmm3     /* pR */
    movsd   8(%rbx),  %xmm4     /* uL */
    movsd   8(%r12),  %xmm5     /* uR */

/* tiny / positivity guard: (v < tiny && v > 0) for rL,rR,pL,pR -> zero flux */
    comisd  %xmm15, %xmm0
    jae     .Lt1
    comisd  %xmm14, %xmm0
    ja      .Lzeroflux
.Lt1:
    comisd  %xmm15, %xmm1
    jae     .Lt2
    comisd  %xmm14, %xmm1
    ja      .Lzeroflux
.Lt2:
    comisd  %xmm15, %xmm2
    jae     .Lt3
    comisd  %xmm14, %xmm2
    ja      .Lzeroflux
.Lt3:
    comisd  %xmm15, %xmm3
    jae     .Lt4
    comisd  %xmm14, %xmm3
    ja      .Lzeroflux
.Lt4:
/* cL = sqrt(gamc*pL/rL), cR = sqrt(gamc*pR/rR) */
    movsd   40(%rbx), %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6        /* cL */
    movsd   40(%r12), %xmm7
    mulsd   %xmm3, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7        /* cR */

/* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd   %xmm4, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm5, %xmm9
    subsd   %xmm7, %xmm9
    minsd   %xmm9, %xmm8        /* SL */
    movsd   %xmm4, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm5, %xmm11
    addsd   %xmm7, %xmm11
    maxsd   %xmm11, %xmm10      /* SR */

/* u2L = uL^2 + vy^2 + vz^2  -> xmm11 */
    movsd   8(%rbx), %xmm11
    mulsd   %xmm11, %xmm11
    movsd   16(%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm11
    movsd   24(%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm11
/* u2R -> xmm12 */
    movsd   8(%r12), %xmm12
    mulsd   %xmm12, %xmm12
    movsd   16(%r12), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm12
    movsd   24(%r12), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm12

/* UL[0..4] */
    movsd   %xmm0, 0(%rsp)      /* rL */
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6        /* rL*uL */
    movsd   %xmm6, 8(%rsp)
    movsd   16(%rbx), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, 16(%rsp)     /* rL*vy */
    movsd   24(%rbx), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, 24(%rsp)     /* rL*vz */
    mulsd   %xmm0, %xmm11       /* rL*u2L */
    mulsd   %xmm13, %xmm11      /* *0.5 */
    addsd   48(%rbx), %xmm11    /* + rhoE */
    movsd   %xmm11, 32(%rsp)
/* UR[0..4] */
    movsd   %xmm1, 40(%rsp)
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 48(%rsp)
    movsd   16(%r12), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 56(%rsp)
    movsd   24(%r12), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 64(%rsp)
    mulsd   %xmm1, %xmm12
    mulsd   %xmm13, %xmm12
    addsd   48(%r12), %xmm12
    movsd   %xmm12, 72(%rsp)
/* FL[0..4] */
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6        /* rL*uL */
    movsd   %xmm6, 80(%rsp)     /* FL[0] */
    mulsd   %xmm4, %xmm6        /* FL[0]*uL */
    addsd   %xmm2, %xmm6
    movsd   %xmm6, 88(%rsp)     /* FL[1] */
    movsd   16(%rbx), %xmm6
    mulsd   80(%rsp), %xmm6
    movsd   %xmm6, 96(%rsp)     /* FL[2] */
    movsd   24(%rbx), %xmm6
    mulsd   80(%rsp), %xmm6
    movsd   %xmm6, 104(%rsp)    /* FL[3] */
    movsd   32(%rsp), %xmm6
    addsd   %xmm2, %xmm6        /* UL[4]+pL */
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, 112(%rsp)    /* FL[4] */
/* FR[0..4] */
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6        /* rR*uR */
    movsd   %xmm6, 120(%rsp)    /* FR[0] */
    mulsd   %xmm5, %xmm6        /* FR[0]*uR */
    addsd   %xmm3, %xmm6
    movsd   %xmm6, 128(%rsp)    /* FR[1] */
    movsd   16(%r12), %xmm6
    mulsd   120(%rsp), %xmm6
    movsd   %xmm6, 136(%rsp)    /* FR[2] */
    movsd   24(%r12), %xmm6
    mulsd   120(%rsp), %xmm6
    movsd   %xmm6, 144(%rsp)    /* FR[3] */
    movsd   72(%rsp), %xmm6
    addsd   %xmm3, %xmm6        /* UR[4]+pR */
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 152(%rsp)    /* FR[4] */

/* if (hybrid && (shock[f] || shock[f+1])) ... */
    testq   %r14, %r14
    jz      .Lnonhyb
    cmpq    $0, 0(%r13)
    jne     .Lhyb
    cmpq    $0, 8(%r13)
    jne     .Lhyb

.Lnonhyb:
    comisd  %xmm14, %xmm8       /* SL >= 0 ? */
    jae     .LcpyFL
/* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
        / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6        /* rR*uR */
    movsd   %xmm4, %xmm9
    mulsd   %xmm0, %xmm9        /* rL*uL */
    movsd   %xmm10, %xmm7
    subsd   %xmm5, %xmm7        /* SR-uR */
    movsd   %xmm8, %xmm11
    subsd   %xmm4, %xmm11       /* SL-uL */
    movsd   %xmm6, %xmm12
    mulsd   %xmm7, %xmm12       /* rR*uR*(SR-uR) */
    mulsd   %xmm11, %xmm9       /* rL*uL*(SL-uL) */
    subsd   %xmm9, %xmm12
    addsd   %xmm2, %xmm12
    subsd   %xmm3, %xmm12       /* numerator */
    mulsd   %xmm1, %xmm7        /* rR*(SR-uR) */
    mulsd   %xmm0, %xmm11       /* rL*(SL-uL) */
    subsd   %xmm11, %xmm7       /* denominator */
    divsd   %xmm7, %xmm12       /* qs */
/* nL, ps = rL*nL*(qs-uL) + pL */
    movsd   %xmm8, %xmm11
    subsd   %xmm4, %xmm11       /* nL */
    movsd   %xmm12, %xmm6
    subsd   %xmm4, %xmm6        /* qs - uL */
    movsd   %xmm0, %xmm9
    mulsd   %xmm11, %xmm9       /* rL*nL */
    mulsd   %xmm6, %xmm9        /* rL*nL*(qs-uL) */
    addsd   %xmm2, %xmm9        /* ps */
    comisd  %xmm14, %xmm12      /* qs >= 0 ? */
    jae     .Lleft
    comisd  %xmm14, %xmm10      /* SR >= 0 ? */
    jae     .Lright
    jmp     .LcpyFR

.Lhyb:
    comisd  %xmm14, %xmm8       /* SL > 0 ? */
    ja      .LcpyFL
    comisd  %xmm14, %xmm10      /* SR < 0 ? */
    jb      .LcpyFR
/* F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   %xmm10, %xmm6
    subsd   %xmm8, %xmm6        /* SR - SL */
    movsd   %xmm10, %xmm0
    mulsd   %xmm8, %xmm0        /* SR*SL */
    xor     %eax, %eax
.Lhll:
    movsd   80(%rsp,%rax,8), %xmm7
    mulsd   %xmm10, %xmm7       /* SR*FL[v] */
    movsd   120(%rsp,%rax,8), %xmm9
    mulsd   %xmm8, %xmm9        /* SL*FR[v] */
    subsd   %xmm9, %xmm7        /* SR*FL - SL*FR */
    movsd   40(%rsp,%rax,8), %xmm9
    subsd   (%rsp,%rax,8), %xmm9 /* UR[v]-UL[v] */
    mulsd   %xmm0, %xmm9        /* * (SR*SL) */
    addsd   %xmm9, %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%rbp,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jb      .Lhll
    jmp     .Lnext

/* left star region: S=SL, U=UL, FF=FL */
.Lleft:
    movsd   %xmm8, %xmm0
    subsd   %xmm12, %xmm0       /* dL = SL - qs */
    movsd   0(%rsp), %xmm6
    mulsd   %xmm11, %xmm6
    divsd   %xmm0, %xmm6        /* US[0] = UL[0]*nL/dL */
    movsd   %xmm6, 160(%rsp)
    subsd   0(%rsp), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   80(%rsp), %xmm6
    movsd   %xmm6, 0(%rbp)
    movsd   160(%rsp), %xmm6
    mulsd   %xmm12, %xmm6       /* US[1] = US[0]*qs */
    subsd   8(%rsp), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   88(%rsp), %xmm6
    movsd   %xmm6, 8(%rbp)
    movsd   16(%rsp), %xmm6
    mulsd   %xmm11, %xmm6
    divsd   %xmm0, %xmm6
    subsd   16(%rsp), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   96(%rsp), %xmm6
    movsd   %xmm6, 16(%rbp)
    movsd   24(%rsp), %xmm6
    mulsd   %xmm11, %xmm6
    divsd   %xmm0, %xmm6
    subsd   24(%rsp), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   104(%rsp), %xmm6
    movsd   %xmm6, 24(%rbp)
    movsd   32(%rsp), %xmm6
    mulsd   %xmm11, %xmm6
    divsd   %xmm0, %xmm6        /* UL[4]*nL/dL */
    movsd   %xmm9, %xmm1
    mulsd   %xmm12, %xmm1       /* ps*qs */
    movsd   %xmm4, %xmm7
    mulsd   %xmm2, %xmm7        /* uL*pL */
    subsd   %xmm7, %xmm1
    divsd   %xmm0, %xmm1        /* (ps*qs - pL*uL)/dL */
    addsd   %xmm1, %xmm6
    subsd   32(%rsp), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   112(%rsp), %xmm6
    movsd   %xmm6, 32(%rbp)
    jmp     .Lnext

/* right star region: S=SR, U=UR, FF=FR */
.Lright:
    movsd   %xmm10, %xmm7
    subsd   %xmm5, %xmm7        /* nR = SR - uR */
    movsd   %xmm10, %xmm0
    subsd   %xmm12, %xmm0       /* dR = SR - qs */
    movsd   40(%rsp), %xmm6
    mulsd   %xmm7, %xmm6
    divsd   %xmm0, %xmm6        /* US[0] = UR[0]*nR/dR */
    movsd   %xmm6, 160(%rsp)
    subsd   40(%rsp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   120(%rsp), %xmm6
    movsd   %xmm6, 0(%rbp)
    movsd   160(%rsp), %xmm6
    mulsd   %xmm12, %xmm6       /* US[1] = US[0]*qs */
    subsd   48(%rsp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   128(%rsp), %xmm6
    movsd   %xmm6, 8(%rbp)
    movsd   56(%rsp), %xmm6
    mulsd   %xmm7, %xmm6
    divsd   %xmm0, %xmm6
    subsd   56(%rsp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   136(%rsp), %xmm6
    movsd   %xmm6, 16(%rbp)
    movsd   64(%rsp), %xmm6
    mulsd   %xmm7, %xmm6
    divsd   %xmm0, %xmm6
    subsd   64(%rsp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   144(%rsp), %xmm6
    movsd   %xmm6, 24(%rbp)
    movsd   72(%rsp), %xmm6
    mulsd   %xmm7, %xmm6
    divsd   %xmm0, %xmm6        /* UR[4]*nR/dR */
    movsd   %xmm9, %xmm1
    mulsd   %xmm12, %xmm1       /* ps*qs */
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        /* uR*pR */
    subsd   %xmm7, %xmm1
    divsd   %xmm0, %xmm1        /* (ps*qs - pR*uR)/dR */
    addsd   %xmm1, %xmm6
    subsd   72(%rsp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   152(%rsp), %xmm6
    movsd   %xmm6, 32(%rbp)
    jmp     .Lnext

.LcpyFL:
    movsd   80(%rsp), %xmm6
    movsd   %xmm6, 0(%rbp)
    movsd   88(%rsp), %xmm6
    movsd   %xmm6, 8(%rbp)
    movsd   96(%rsp), %xmm6
    movsd   %xmm6, 16(%rbp)
    movsd   104(%rsp), %xmm6
    movsd   %xmm6, 24(%rbp)
    movsd   112(%rsp), %xmm6
    movsd   %xmm6, 32(%rbp)
    jmp     .Lnext

.LcpyFR:
    movsd   120(%rsp), %xmm6
    movsd   %xmm6, 0(%rbp)
    movsd   128(%rsp), %xmm6
    movsd   %xmm6, 8(%rbp)
    movsd   136(%rsp), %xmm6
    movsd   %xmm6, 16(%rbp)
    movsd   144(%rsp), %xmm6
    movsd   %xmm6, 24(%rbp)
    movsd   152(%rsp), %xmm6
    movsd   %xmm6, 32(%rbp)
    jmp     .Lnext

.Lzeroflux:
    movsd   %xmm14, 0(%rbp)
    movsd   %xmm14, 8(%rbp)
    movsd   %xmm14, 16(%rbp)
    movsd   %xmm14, 24(%rbp)
    movsd   %xmm14, 32(%rbp)

.Lnext:
    add     $56, %rbx
    add     $56, %r12
    add     $40, %rbp
    add     $8, %r13
    dec     %r15
    jnz     .Lloop

    add     $216, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
