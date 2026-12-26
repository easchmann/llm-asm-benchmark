/*
 * ni_faceflux - WENO5 reconstruction + flattening + HLL/HLLC Riemann flux
 *               + artificial viscosity.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.  SSE2 only.
 * No external calls; all buffers allocated on the stack.
 */

    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function
    .p2align 4
ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp                    /* rsp = rbp-104; slots -48..-104   */

    /* ---- save arguments ---- */
    mov     %rdi, -48(%rbp)              /* n                                */
    mov     %rcx, -56(%rbp)              /* hybrid                           */
    mov     %r8,  %r13                   /* flux                             */
    mov     %rsi, %r12                   /* q                                */
    mov     %rdx, %r14                   /* shock                            */
    movsd   %xmm0, -64(%rbp)             /* tiny                             */
    movsd   %xmm1, -72(%rbp)             /* smalldens                        */
    movsd   %xmm2, -80(%rbp)             /* smallpres                        */
    movsd   %xmm3, -88(%rbp)             /* cvisc                            */

    /* stack: scratch(256) | flat(8m) | left(56m) | right(56m), m = n+2 */
    mov     %rdi, %rax
    add     $2, %rax
    imul    $120, %rax, %rax
    add     $256, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %rbx                   /* scratch base (kept in rbx)       */
    mov     %rdi, %rcx
    add     $2, %rcx
    shl     $3, %rcx                     /* 8*(n+2)                          */
    mov     %rbx, %rax
    add     $256, %rax                   /* flat                             */
    mov     %rax, %r9
    add     %rcx, %r9                    /* left                             */
    mov     %r9, -96(%rbp)
    imul    $7, %rcx, %rcx               /* 56*(n+2)                         */
    add     %rcx, %r9                    /* right                            */
    mov     %r9, -104(%rbp)

    mov     -48(%rbp), %r15
    inc     %r15                         /* bound = n+1 (last index n+1)     */

/* ================================================================ */
/* Step 1: flattening coefficient flat[i], i = 0..n+1 (cell c=i-1)   */
/*   r11 = 56*i; cell c base = r11+112                              */
/*   p[c-2]=r11+32  p[c-1]=r11+88  p[c]=r11+144  p[c+1]=r11+200     */
/*   p[c+2]=r11+256  u[c]=r11+120  u[c+1]=r11+176  gamma[c]=r11+152 */
/* ================================================================ */
    lea     256(%rbx), %r8               /* flat                             */
    xor     %ecx, %ecx                   /* i = 0                            */
    xor     %r11d, %r11d                 /* 56*i                             */
.La_loop:
    /* d1 = |p[c+1] - p[c-1]| */
    movsd   200(%r12,%r11), %xmm0
    movsd   88(%r12,%r11), %xmm1
    subsd   %xmm1, %xmm0
    andpd   m_abs(%rip), %xmm0           /* d1                               */
    movaps  %xmm0, %xmm9
    /* d2 = |p[c+2] - p[c-2]| */
    movsd   256(%r12,%r11), %xmm1
    movsd   32(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    andpd   m_abs(%rip), %xmm1           /* d2                               */
    maxsd   ceps99(%rip), %xmm1
    divsd   %xmm1, %xmm0                 /* b = d1 / max(d2, 1e-99)          */
    movsd   c085(%rip), %xmm3
    subsd   %xmm0, %xmm3
    divsd   c010(%rip), %xmm3
    minsd   cone(%rip), %xmm3
    maxsd   czero(%rip), %xmm3           /* a                                */
    /* z = d1 / (gamma[c]*p[c]) */
    movsd   152(%r12,%r11), %xmm4        /* gamma[c]                         */
    movsd   144(%r12,%r11), %xmm5        /* p[c]                             */
    mulsd   %xmm5, %xmm4
    movaps  %xmm9, %xmm0
    divsd   %xmm4, %xmm0                 /* z                                */
    movsd   cone(%rip), %xmm6            /* g = 1                            */
    movsd   176(%r12,%r11), %xmm7        /* u[c+1]                           */
    movsd   120(%r12,%r11), %xmm8        /* u[c]                             */
    comisd  %xmm8, %xmm7
    jae     .La_no
    movsd   c075(%rip), %xmm9
    subsd   %xmm0, %xmm9                 /* (0.75 - z)/0.50                  */
    divsd   c05(%rip), %xmm9
    minsd   cone(%rip), %xmm9
    maxsd   %xmm3, %xmm9                 /* max(a, min(1, ...))              */
    movaps  %xmm9, %xmm6
.La_no:
    minsd   cone(%rip), %xmm6
    movsd   %xmm6, (%r8,%rcx,8)          /* flat[i]                          */
    add     $56, %r11
    inc     %rcx
    cmp     %r15, %rcx
    jle     .La_loop

/* ================================================================ */
/* Step 2: WENO face states, i = 0..n+1, k = 0..6                    */
/*   r10 = q + 56*i ; r9 = left + 56*i ; r8 = right + 56*i           */
/*   rdx = 8*k ; rdi = flat ; rcx = i ; s_j at r10 + 56*j + rdx      */
/* ================================================================ */
    mov     %r12, %r10
    mov     -96(%rbp), %r9
    mov     -104(%rbp), %r8
    lea     256(%rbx), %rdi              /* flat                             */
    xor     %ecx, %ecx                   /* i = 0                            */
.Lb_loop:
    xor     %edx, %edx                   /* 8*k                              */
.Lb_inner:
    movsd   (%r10,%rdx), %xmm0           /* s0  (cell c-2)                   */
    movsd   56(%r10,%rdx), %xmm1         /* s1  (c-1)                        */
    movsd   112(%r10,%rdx), %xmm2        /* s2  (c)                          */
    movsd   168(%r10,%rdx), %xmm3        /* s3  (c+1)                        */
    movsd   224(%r10,%rdx), %xmm4        /* s4  (c+2)                        */
    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   c7(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   c11(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, (%rbx)
    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   c5(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movaps  %xmm1, %xmm6
    xorpd   m_neg(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 8(%rbx)
    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c5(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 16(%rbx)
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   c5(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movaps  %xmm0, %xmm6
    xorpd   m_neg(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 24(%rbx)
    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   c5(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 32(%rbx)
    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   c11(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c7(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 40(%rbx)
    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movaps  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   c1312(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   c4(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    movaps  %xmm0, %xmm6
    subsd   %xmm8, %xmm6
    movsd   c3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   c025(%rip), %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm5
    movaps  %xmm5, %xmm11                /* b1                               */
    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   c2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movaps  %xmm1, %xmm5
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c1312(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movaps  %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c025(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm6
    movaps  %xmm6, %xmm12                /* b2                               */
    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   c2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    movaps  %xmm2, %xmm5
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c1312(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   c3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c4(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c025(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm6
    movaps  %xmm6, %xmm13                /* b3                               */
    /* tau = |b1 - b3| ; ck = 1 + tau/(bk + 1e-36) */
    movaps  %xmm11, %xmm5
    subsd   %xmm13, %xmm5
    andpd   m_abs(%rip), %xmm5           /* tau                              */
    movaps  %xmm11, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   cone(%rip), %xmm7            /* c1                               */
    movaps  %xmm12, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm8
    divsd   %xmm6, %xmm8
    addsd   cone(%rip), %xmm8            /* c2                               */
    movaps  %xmm13, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm9
    divsd   %xmm6, %xmm9
    addsd   cone(%rip), %xmm9            /* c3                               */
    /* right weights (0.1, 0.6, 0.3)*ck, normalize, r = sum wk*Rk */
    movsd   c01(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   c06(%rip), %xmm14
    mulsd   %xmm8, %xmm14
    movsd   c03(%rip), %xmm15
    mulsd   %xmm9, %xmm15
    movaps  %xmm10, %xmm5
    addsd   %xmm14, %xmm5
    addsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm10
    divsd   %xmm5, %xmm14
    divsd   %xmm5, %xmm15
    movsd   (%rbx), %xmm0                /* R1                               */
    mulsd   %xmm10, %xmm0
    movsd   8(%rbx), %xmm1               /* R2                               */
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rbx), %xmm1              /* R3                               */
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0                 /* r                                */
    /* left weights (0.3, 0.6, 0.1)*ck, normalize, l = sum wk*Lk */
    movsd   c03(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   c06(%rip), %xmm14
    mulsd   %xmm8, %xmm14
    movsd   c01(%rip), %xmm15
    mulsd   %xmm9, %xmm15
    movaps  %xmm10, %xmm5
    addsd   %xmm14, %xmm5
    addsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm10
    divsd   %xmm5, %xmm14
    divsd   %xmm5, %xmm15
    movsd   24(%rbx), %xmm1              /* L1                               */
    mulsd   %xmm10, %xmm1
    movsd   32(%rbx), %xmm4              /* L2                               */
    mulsd   %xmm14, %xmm4
    addsd   %xmm4, %xmm1
    movsd   40(%rbx), %xmm4              /* L3                               */
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm1                 /* l                                */
    /* flatten blend toward s2 */
    movsd   (%rdi,%rcx,8), %xmm3         /* flat[i]                          */
    movsd   cone(%rip), %xmm5
    subsd   %xmm3, %xmm5                 /* 1 - f                            */
    movaps  %xmm5, %xmm4
    mulsd   %xmm2, %xmm4                 /* (1-f)*s2                         */
    mulsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0                 /* r                                */
    mulsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1                 /* l                                */
    /* TVD limiter: if (r - s2)*(s2 - l) <= 0 then l = r = s2 */
    movaps  %xmm0, %xmm5
    subsd   %xmm2, %xmm5
    movaps  %xmm2, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm5
    comisd  czero(%rip), %xmm5
    ja      .Lb_keep
    movaps  %xmm2, %xmm0
    movaps  %xmm2, %xmm1
.Lb_keep:
    movsd   %xmm1, (%r9,%rdx)            /* left[i][k] = l                   */
    movsd   %xmm0, (%r8,%rdx)            /* right[i][k] = r                  */
    add     $8, %rdx
    cmp     $56, %rdx
    jb      .Lb_inner
    /* clamp rho (k=0) and p (k=4) on both states */
    movsd   (%r9), %xmm0
    maxsd   -72(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   32(%r9), %xmm0
    maxsd   -80(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   (%r8), %xmm0
    maxsd   -72(%rbp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    maxsd   -80(%rbp), %xmm0
    movsd   %xmm0, 32(%r8)
    add     $56, %r10
    add     $56, %r9
    add     $56, %r8
    inc     %rcx
    cmp     %r15, %rcx
    jle     .Lb_loop

/* ================================================================ */
/* Steps 3 + 4: face loop, f = 0..n ; r11 = 56*f ; r9 = 40*f         */
/*   L = right[f-1]  -> right buffer index f     (r15)               */
/*   R = left[f]     -> left buffer index f+1    (rsi = left + 56)   */
/* ================================================================ */
    mov     -104(%rbp), %r15             /* right                            */
    mov     -96(%rbp), %rsi              /* left                             */
    add     $56, %rsi
    xor     %ecx, %ecx                   /* f = 0                            */
    xor     %r11d, %r11d
    xor     %r9d, %r9d
.Lc_loop:
    cmp     -48(%rbp), %rcx
    jg      .Lc_done
    /* L state */
    movsd   (%r15,%r11), %xmm0           /* rhoL                             */
    movsd   8(%r15,%r11), %xmm1          /* uL                               */
    movsd   16(%r15,%r11), %xmm2         /* vL                               */
    movsd   24(%r15,%r11), %xmm3         /* wL                               */
    movsd   32(%r15,%r11), %xmm4         /* pL                               */
    movsd   40(%r15,%r11), %xmm5         /* gL                               */
    movsd   48(%r15,%r11), %xmm13        /* reL                              */
    /* R state */
    movsd   (%rsi,%r11), %xmm6           /* rhoR                             */
    movsd   8(%rsi,%r11), %xmm7          /* uR                               */
    movsd   16(%rsi,%r11), %xmm8         /* vR                               */
    movsd   24(%rsi,%r11), %xmm9         /* wR                               */
    movsd   32(%rsi,%r11), %xmm10        /* pR                               */
    movsd   40(%rsi,%r11), %xmm11        /* gR                               */
    movsd   48(%rsi,%r11), %xmm14        /* reR                              */
    /* zero flux if min(rhoL, rhoR, pL, pR) < tiny */
    movaps  %xmm0, %xmm12
    minsd   %xmm6, %xmm12
    minsd   %xmm4, %xmm12
    minsd   %xmm10, %xmm12
    comisd  -64(%rbp), %xmm12
    jb      .Lc_zero
    /* U_L -> scratch 0..39, spills: rhoL=200 uL=184 pL=168 */
    movsd   %xmm0, (%rbx)                /* U_L0                             */
    movsd   %xmm0, 200(%rbx)
    movaps  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 8(%rbx)              /* U_L1 = rhoL*uL                   */
    movaps  %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 16(%rbx)             /* U_L2                             */
    movaps  %xmm0, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, 24(%rbx)             /* U_L3                             */
    movaps  %xmm1, %xmm15
    mulsd   %xmm1, %xmm15
    movaps  %xmm2, %xmm12
    mulsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm15
    movaps  %xmm3, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm15
    mulsd   c05(%rip), %xmm15
    mulsd   %xmm0, %xmm15
    addsd   %xmm13, %xmm15
    movsd   %xmm15, 32(%rbx)             /* U_L4                             */
    movsd   %xmm1, 184(%rbx)
    movsd   %xmm4, 168(%rbx)
    /* U_R -> scratch 40..79, spills: rhoR=208 uR=192 pR=176 */
    movsd   %xmm6, 40(%rbx)              /* U_R0                             */
    movsd   %xmm6, 208(%rbx)
    movaps  %xmm6, %xmm15
    mulsd   %xmm7, %xmm15
    movsd   %xmm15, 48(%rbx)             /* U_R1                             */
    movaps  %xmm6, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 56(%rbx)             /* U_R2                             */
    movaps  %xmm6, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 64(%rbx)             /* U_R3                             */
    movaps  %xmm7, %xmm15
    mulsd   %xmm7, %xmm15
    movaps  %xmm8, %xmm12
    mulsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm15
    movaps  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm15
    mulsd   c05(%rip), %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 72(%rbx)             /* U_R4                             */
    movsd   %xmm7, 192(%rbx)
    movsd   %xmm10, 176(%rbx)
    /* sound speeds */
    movaps  %xmm5, %xmm1
    mulsd   %xmm4, %xmm1
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm1                 /* cL                               */
    movaps  %xmm1, %xmm3                 /* cL saved                         */
    movaps  %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    divsd   %xmm6, %xmm2
    sqrtsd  %xmm2, %xmm2                 /* cR                               */
    movsd   184(%rbx), %xmm1             /* uL                               */
    movaps  %xmm1, %xmm12
    subsd   %xmm3, %xmm12                /* uL - cL                          */
    movaps  %xmm7, %xmm13
    subsd   %xmm2, %xmm13                /* uR - cR                          */
    minsd   %xmm13, %xmm12
    movaps  %xmm12, %xmm4                /* SL                               */
    movaps  %xmm1, %xmm13
    addsd   %xmm3, %xmm13                /* uL + cL                          */
    movaps  %xmm7, %xmm14
    addsd   %xmm2, %xmm14                /* uR + cR                          */
    maxsd   %xmm14, %xmm13
    movaps  %xmm13, %xmm5                /* SR                               */
    /* F_L -> scratch 80..119 */
    movsd   8(%rbx), %xmm0
    movsd   %xmm0, 80(%rbx)              /* F_L0                             */
    movsd   8(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    addsd   168(%rbx), %xmm0
    movsd   %xmm0, 88(%rbx)              /* F_L1                             */
    movsd   16(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 96(%rbx)              /* F_L2                             */
    movsd   24(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 104(%rbx)             /* F_L3                             */
    movsd   32(%rbx), %xmm0
    addsd   168(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 112(%rbx)             /* F_L4                             */
    /* F_R -> scratch 120..159 */
    movsd   48(%rbx), %xmm0
    movsd   %xmm0, 120(%rbx)             /* F_R0                             */
    movsd   48(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    addsd   176(%rbx), %xmm0
    movsd   %xmm0, 128(%rbx)             /* F_R1                             */
    movsd   56(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 136(%rbx)             /* F_R2                             */
    movsd   64(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 144(%rbx)             /* F_R3                             */
    movsd   72(%rbx), %xmm0
    addsd   176(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 152(%rbx)             /* F_R4                             */
    /* branch selection */
    mov     -56(%rbp), %rax
    test    %rax, %rax
    jz      .Lc_slcheck
    mov     (%r14,%rcx,8), %rax          /* shock[cell f-1]                  */
    or      8(%r14,%rcx,8), %rax         /* shock[cell f]                    */
    jz      .Lc_slcheck
    /* hybrid on shock: F_L if SL > 0 ; F_R if SR < 0 ; else HLL */
    comisd  czero(%rip), %xmm4
    ja      .Lc_outfl
    comisd  czero(%rip), %xmm5
    jb      .Lc_outfr
    jmp     .Lc_hll
.Lc_slcheck:
    comisd  czero(%rip), %xmm4
    jae     .Lc_outfl                    /* SL >= 0 -> F_L                   */
    comisd  czero(%rip), %xmm5
    jb      .Lc_outfr                    /* SR < 0 -> F_R                    */
    /* ---------------- HLLC ---------------- */
.Lc_hllc:
    movsd   200(%rbx), %xmm0             /* rhoL                             */
    movaps  %xmm4, %xmm6
    subsd   184(%rbx), %xmm6
    mulsd   %xmm0, %xmm6                 /* lm = rhoL*(SL - uL)              */
    movsd   208(%rbx), %xmm7             /* rhoR                             */
    movaps  %xmm5, %xmm8
    subsd   192(%rbx), %xmm8
    mulsd   %xmm7, %xmm8                 /* rm = rhoR*(SR - uR)              */
    movaps  %xmm8, %xmm9
    mulsd   192(%rbx), %xmm9             /* rm*uR                            */
    movaps  %xmm6, %xmm10
    mulsd   184(%rbx), %xmm10            /* lm*uL                            */
    subsd   %xmm10, %xmm9
    movsd   168(%rbx), %xmm10            /* pL                               */
    subsd   176(%rbx), %xmm10            /* pL - pR                          */
    addsd   %xmm10, %xmm9
    movaps  %xmm8, %xmm10
    subsd   %xmm6, %xmm10                /* rm - lm                          */
    divsd   %xmm10, %xmm9                /* qs                               */
    movaps  %xmm9, %xmm10
    subsd   184(%rbx), %xmm10            /* qs - uL                          */
    mulsd   %xmm6, %xmm10
    addsd   168(%rbx), %xmm10            /* ps = lm*(qs-uL) + pL             */
    comisd  czero(%rip), %xmm9
    jb      .Lc_selR
    movaps  %xmm4, %xmm11                /* S = SL                           */
    lea     (%rbx), %r8                  /* U_K = U_L                        */
    lea     80(%rbx), %rdx               /* F_K = F_L                        */
    movsd   200(%rbx), %xmm0             /* rhoK                             */
    movsd   184(%rbx), %xmm1             /* uK                               */
    movsd   168(%rbx), %xmm2             /* pK                               */
    jmp     .Lc_hllc2
.Lc_selR:
    movaps  %xmm5, %xmm11                /* S = SR                           */
    lea     40(%rbx), %r8                /* U_K = U_R                        */
    lea     120(%rbx), %rdx              /* F_K = F_R                        */
    movsd   208(%rbx), %xmm0
    movsd   192(%rbx), %xmm1
    movsd   176(%rbx), %xmm2
.Lc_hllc2:
    movaps  %xmm11, %xmm3
    subsd   %xmm1, %xmm3                 /* nk = S - uK                      */
    movaps  %xmm11, %xmm15
    subsd   %xmm9, %xmm15                /* dk = S - qs                      */
    movaps  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    divsd   %xmm15, %xmm6                /* Us0 = rhoK*nk/dk                 */
    movaps  %xmm6, %xmm7
    mulsd   %xmm9, %xmm7                 /* Us1 = Us0*qs                     */
    movsd   16(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    divsd   %xmm15, %xmm12               /* Us2 = U_K2*nk/dk                 */
    movsd   24(%r8), %xmm13
    mulsd   %xmm3, %xmm13
    divsd   %xmm15, %xmm13               /* Us3                              */
    movsd   32(%r8), %xmm14
    mulsd   %xmm3, %xmm14                /* U4*nk                            */
    movaps  %xmm10, %xmm8                /* ps                               */
    mulsd   %xmm9, %xmm8                 /* ps*qs                            */
    addsd   %xmm8, %xmm14
    movaps  %xmm2, %xmm8
    mulsd   %xmm1, %xmm8                 /* pK*uK                            */
    subsd   %xmm8, %xmm14
    divsd   %xmm15, %xmm14               /* Us4                              */
    movsd   %xmm6, 216(%rbx)
    movsd   %xmm7, 224(%rbx)
    movsd   %xmm12, 232(%rbx)
    movsd   %xmm13, 240(%rbx)
    movsd   %xmm14, 248(%rbx)
    movsd   216(%rbx), %xmm8
    subsd   (%r8), %xmm8
    mulsd   %xmm11, %xmm8
    addsd   (%rdx), %xmm8
    movsd   %xmm8, (%r13,%r9,1)
    movsd   224(%rbx), %xmm8
    subsd   8(%r8), %xmm8
    mulsd   %xmm11, %xmm8
    addsd   8(%rdx), %xmm8
    movsd   %xmm8, 8(%r13,%r9,1)
    subsd   16(%r8), %xmm12
    mulsd   %xmm11, %xmm12
    addsd   16(%rdx), %xmm12
    movsd   %xmm12, 16(%r13,%r9,1)
    subsd   24(%r8), %xmm13
    mulsd   %xmm11, %xmm13
    addsd   24(%rdx), %xmm13
    movsd   %xmm13, 24(%r13,%r9,1)
    subsd   32(%r8), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   32(%rdx), %xmm14
    movsd   %xmm14, 32(%r13,%r9,1)
    jmp     .Lc_visc
    /* ---------------- HLL (hybrid, on shock) ---------------- */
.Lc_hll:
    movaps  %xmm5, %xmm15
    mulsd   %xmm4, %xmm15                /* SR*SL                            */
    movaps  %xmm5, %xmm14
    subsd   %xmm4, %xmm14                /* SR - SL                          */
    movsd   %xmm5, %xmm0
    mulsd   80(%rbx), %xmm0              /* SR*F_L0                          */
    movsd   %xmm4, %xmm1
    mulsd   120(%rbx), %xmm1             /* SL*F_R0                          */
    subsd   %xmm1, %xmm0
    movsd   40(%rbx), %xmm1
    subsd   (%rbx), %xmm1                /* U_R0 - U_L0                      */
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   88(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   128(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   48(%rbx), %xmm1
    subsd   8(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   96(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   136(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    subsd   16(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   104(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   144(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   64(%rbx), %xmm1
    subsd   24(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   112(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   152(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rbx), %xmm1
    subsd   32(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
    /* ---------------- fixed upwind states ---------------- */
.Lc_outfl:
    movsd   80(%rbx), %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   88(%rbx), %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   96(%rbx), %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   104(%rbx), %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   112(%rbx), %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
.Lc_outfr:
    movsd   120(%rbx), %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   128(%rbx), %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   136(%rbx), %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   144(%rbx), %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   152(%rbx), %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
.Lc_zero:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   %xmm0, 32(%r13,%r9,1)
    /* ---------------- artificial viscosity ---------------- */
.Lc_visc:
    /* cell A = q cell f-1 (base 56*f+112), cell B = cell f (+56) */
    movsd   120(%r12,%r11), %xmm0        /* uA                               */
    subsd   176(%r12,%r11), %xmm0        /* uA - uB                          */
    maxsd   czero(%rip), %xmm0
    mulsd   -88(%rbp), %xmm0             /* nu = cvisc * max(uA-uB, 0)       */
    /* component 0: mass */
    movsd   112(%r12,%r11), %xmm1
    subsd   168(%r12,%r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%r9,1), %xmm1
    movsd   %xmm1, (%r13,%r9,1)
    /* component 1: x-momentum */
    movsd   112(%r12,%r11), %xmm1
    mulsd   120(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   176(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%r13,%r9,1), %xmm1
    movsd   %xmm1, 8(%r13,%r9,1)
    /* component 2: y-momentum */
    movsd   112(%r12,%r11), %xmm1
    mulsd   128(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   184(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%r13,%r9,1), %xmm1
    movsd   %xmm1, 16(%r13,%r9,1)
    /* component 3: z-momentum */
    movsd   112(%r12,%r11), %xmm1
    mulsd   136(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   192(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%r13,%r9,1), %xmm1
    movsd   %xmm1, 24(%r13,%r9,1)
    /* component 4: energy */
    movsd   120(%r12,%r11), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   128(%r12,%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   136(%r12,%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   c05(%rip), %xmm1
    movsd   112(%r12,%r11), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   160(%r12,%r11), %xmm4        /* EA                               */
    movsd   176(%r12,%r11), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   184(%r12,%r11), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   192(%r12,%r11), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   c05(%rip), %xmm5
    movsd   168(%r12,%r11), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   216(%r12,%r11), %xmm6        /* EB                               */
    subsd   %xmm6, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   32(%r13,%r9,1), %xmm4
    movsd   %xmm4, 32(%r13,%r9,1)
    add     $56, %r11
    add     $40, %r9
    inc     %rcx
    jmp     .Lc_loop

.Lc_done:
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ================================================================ */
    .section .rodata
    .align 16
m_abs:   .quad 0x7FFFFFFFFFFFFFFF
         .quad 0x7FFFFFFFFFFFFFFF
    .align 16
m_neg:   .quad 0x8000000000000000
         .quad 0x8000000000000000
c01:     .double 0.1
c03:     .double 0.3
c025:    .double 0.25
c05:     .double 0.5
c06:     .double 0.6
c2:      .double 2.0
c3:      .double 3.0
c4:      .double 4.0
c5:      .double 5.0
c6:      .double 6.0
c7:      .double 7.0
c11:     .double 11.0
cone:    .double 1.0
czero:   .double 0.0
c085:    .double 0.85
c010:    .double 0.10
c075:    .double 0.75
c1312:   .double 1.0833333333333333
ceps36:  .double 1e-36
ceps99:  .double 1e-99
