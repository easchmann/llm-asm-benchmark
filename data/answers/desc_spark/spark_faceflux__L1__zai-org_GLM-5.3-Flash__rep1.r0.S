/* spark_faceflux -- x86-64 GNU as, AT&T syntax, System V ABI.
   Uses only SSE2 scalar double math. No external calls.

   Register dedication:
     rbx  = flux, r12 = n, r13 = q, r14 = shock, r15 = frame base,
     rbp  = scratch base, r9 = hybrid, r10/r11 = loop counters,
     xmm8 = smalldens, xmm9 = smallpres, xmm10 = tiny, xmm11 = cvisc

   Frame layout (frame base r15), one 136-byte entry per cell c=-1..n:
     +0   : right[c][0..6]  (7 doubles)
     +64  : left[c][0..6]   (7 doubles)
     +128 : flat[c]
   Scratch region starts at rbp (= frame end), step2 uses 0..127,
   step 3 uses 160..559.
*/
    .section .rodata
    .align 16
.Lone:     .double 1.0
.Lzero:    .double 0.0
.L1e99:    .double 1e-99
.L1e36:    .double 1e-36
.Lp85:     .double 0.85
.Lp75:     .double 0.75
.Lten:     .double 10.0
.Ltwo:     .double 2.0
.L1312:    .double 1.0833333333333333      /* 13/12 */
.Lquart:   .double 0.25
.Lsix:     .double 6.0
.Lseven:   .double 7.0
.Leleven:  .double 11.0
.Lfive:    .double 5.0
.Lw01:     .double 0.1
.Lw06:     .double 0.6
.Lw03:     .double 0.3
.Lhalf:    .double 0.5
.Labs:
    .align 16
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* WENO_W wc1,wc2,wc3 : w_k = wc_k*c_k / sum, stored at rbp+96,104,112.
   uses c1,c2,c3 at rbp+32,40,48 */
    .macro WENO_W wc1, wc2, wc3
    movsd  32(%rbp), %xmm5
    mulsd  \wc1(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  \wc2(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  \wc3(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5              /* asum */
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)           /* w1 */
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)          /* w2 */
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)          /* w3 */
    .endm

/* COMPUTE_UF sb,ub,fb,eb : compute E, U[5] and F[5] of the state at rbp+sb. */
    .macro COMPUTE_UF sb, ub, fb, eb
    movsd  \sb+8(%rbp), %xmm0        /* u */
    movsd  \sb+16(%rbp), %xmm1       /* v */
    movsd  \sb+24(%rbp), %xmm2       /* w */
    movsd  \sb(%rbp), %xmm6          /* rho */
    movsd  %xmm0, %xmm3
    mulsd  %xmm0, %xmm3              /* u^2 */
    movsd  %xmm1, %xmm4
    mulsd  %xmm1, %xmm4              /* v^2 */
    addsd  %xmm4, %xmm3
    movsd  %xmm2, %xmm4
    mulsd  %xmm2, %xmm4              /* w^2 */
    addsd  %xmm4, %xmm3              /* ke */
    movsd  .Lhalf(%rip), %xmm5
    mulsd  %xmm6, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  \sb+48(%rbp), %xmm5       /* E */
    movsd  %xmm5, \eb(%rbp)
    movsd  %xmm6, \ub(%rbp)          /* U0 = rho */
    movsd  %xmm6, %xmm7
    mulsd  %xmm0, %xmm7              /* rho*u */
    movsd  %xmm7, \ub+8(%rbp)        /* U1 */
    movsd  %xmm7, \fb(%rbp)          /* F0 = rho*u */
    mulsd  %xmm0, %xmm7              /* rho*u^2 */
    addsd  \sb+32(%rbp), %xmm7       /* +p */
    movsd  %xmm7, \fb+8(%rbp)        /* F1 */
    movsd  %xmm6, %xmm7
    mulsd  %xmm1, %xmm7              /* rho*v */
    movsd  %xmm7, \ub+16(%rbp)       /* U2 */
    mulsd  %xmm0, %xmm7              /* rho*u*v */
    movsd  %xmm7, \fb+16(%rbp)       /* F2 */
    movsd  %xmm6, %xmm7
    mulsd  %xmm2, %xmm7              /* rho*w */
    movsd  %xmm7, \ub+24(%rbp)       /* U3 */
    mulsd  %xmm0, %xmm7              /* rho*u*w */
    movsd  %xmm7, \fb+24(%rbp)       /* F3 */
    movsd  %xmm5, \ub+32(%rbp)       /* U4 = E */
    addsd  \sb+32(%rbp), %xmm5
    mulsd  %xmm0, %xmm5              /* (E+p)*u */
    movsd  %xmm5, \fb+32(%rbp)       /* F4 */
    .endm

/* COMPC gb,pb,rb,ub,cl,ch : candidates u-c -> cl, u+c -> ch */
    .macro COMPC gb, pb, rb, ub, cl, ch
    movsd  \gb(%rbp), %xmm0
    mulsd  \pb(%rbp), %xmm0
    divsd  \rb(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  \ub(%rbp), %xmm1
    movsd  %xmm1, %xmm2
    subsd  %xmm0, %xmm2              /* u-c */
    addsd  %xmm0, %xmm1              /* u+c */
    movsd  %xmm2, \cl(%rbp)
    movsd  %xmm1, \ch(%rbp)
    .endm

    .macro COPY5 s, d
    movsd  \s(%rbp), %xmm0
    movsd  %xmm0, \d(%rbp)
    movsd  \s+8(%rbp), %xmm0
    movsd  %xmm0, \d+8(%rbp)
    movsd  \s+16(%rbp), %xmm0
    movsd  %xmm0, \d+16(%rbp)
    movsd  \s+24(%rbp), %xmm0
    movsd  %xmm0, \d+24(%rbp)
    movsd  \s+32(%rbp), %xmm0
    movsd  %xmm0, \d+32(%rbp)
    .endm

/* TINYTEST off : if  (0 < x < tiny) -> zero flux */
    .macro TINYTEST off
    movsd  \off(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    9f
    comisd .Lzero(%rip), %xmm0
    jbe    9f
    jmp    .LzeroF
9:
    .endm

/* HLLFACE off : F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
    .macro HLLFACE off
    movsd  312(%rbp), %xmm0          /* SR */
    mulsd  416+\off(%rbp), %xmm0     /* SR*FL[v] */
    movsd  304(%rbp), %xmm1          /* SL */
    mulsd  456+\off(%rbp), %xmm1     /* SL*FR[v] */
    subsd  %xmm1, %xmm0
    movsd  312(%rbp), %xmm1
    mulsd  304(%rbp), %xmm1          /* SR*SL */
    movsd  376+\off(%rbp), %xmm2     /* UR[v] */
    subsd  336+\off(%rbp), %xmm2     /* - UL[v] */
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    movsd  312(%rbp), %xmm1
    subsd  304(%rbp), %xmm1          /* SR-SL */
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 496+\off(%rbp)
    .endm

spark_faceflux:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    movsd  %xmm0, %xmm10             /* tiny */
    movsd  %xmm1, %xmm8              /* smalldens */
    movsd  %xmm2, %xmm9              /* smallpres */
    movsd  %xmm3, %xmm11             /* cvisc */
    movq   %rdi, %r12                /* n */
    movq   %rsi, %r13                /* q */
    movq   %rdx, %r14                /* shock */
    movq   %r8,  %rbx                /* flux */
    movq   %rcx, %r9                /* hybrid */

    /* frame: ((n+2)*136 + 576 + 63) & ~63 */
    movq   %r12, %rax
    addq   $2, %rax
    imulq  $136, %rax, %rax
    addq   $639, %rax
    andq   $-64, %rax
    subq   %rax, %rsp
    movq   %rsp, %r15                /* frame base */
    movq   %r12, %rax
    addq   $2, %rax
    imulq  $136, %rax, %rax
    movq   %r15, %rbp
    addq   %rax, %rbp                /* scratch base */

/* ---------- 1. flattening coefficients ---------- */
    xorl   %r10d, %r10d              /* cc = 0 */
.L1c:
    movsd  .Lone(%rip), %xmm12       /* m = 1 */
    leaq   -2(%r10), %rsi            /* j = cc-2 */
    xorl   %r11d, %r11d
.L1j:
    imulq  $56, %rsi, %rax
    addq   %r13, %rax
    addq   $224, %rax                /* = &q[7*j+28] */
    movsd  88(%rax), %xmm0
    subsd  -24(%rax), %xmm0          /* p[j+1]-p[j-1] */
    andpd  .Labs(%rip), %xmm0        /* d1 */
    movsd  144(%rax), %xmm1
    subsd  -80(%rax), %xmm1          /* p[j+2]-p[j-2] */
    andpd  .Labs(%rip), %xmm1        /* d2 */
    movsd  .L1e99(%rip), %xmm2
    maxsd  %xmm1, %xmm2
    movsd  %xmm0, %xmm3
    divsd  %xmm2, %xmm3              /* beta */
    movsd  40(%rax), %xmm4
    mulsd  32(%rax), %xmm4           /* gamma[j]*p[j] */
    movsd  %xmm0, %xmm2
    divsd  %xmm4, %xmm2              /* z */
    movsd  .Lp85(%rip), %xmm5
    subsd  %xmm3, %xmm5              /* 0.85-beta */
    mulsd  .Lten(%rip), %xmm5
    movsd  .Lone(%rip), %xmm6
    minsd  %xmm6, %xmm5
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm5              /* g = clamp01((0.85-beta)/0.1) */
    movsd  64(%rax), %xmm6           /* u[j+1] */
    comisd  -48(%rax), %xmm6         /* u[j+1] < u[j-1] ? */
    jae    1f
    movsd  .Lp75(%rip), %xmm6
    subsd  %xmm2, %xmm6              /* 0.75-z */
    mulsd  .Ltwo(%rip), %xmm6
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm6
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm6
    maxsd  %xmm6, %xmm5
    jmp    2f
1:  movsd  .Lone(%rip), %xmm5
2:  minsd  %xmm5, %xmm12             /* m = min(m, g) */
    incq   %rsi
    incq   %r11
    cmpl   $3, %r11d
    jl     .L1j
    imulq  $136, %r10, %rax
    movsd  %xmm12, 128(%r15,%rax)    /* flat[cc] = m */
    incq   %r10
    leaq   1(%r12), %rcx
    cmpq   %rcx, %r10
    jle    .L1c

/* ---------- 2. face states (WENO reconstruction) ---------- */
    xorl   %r10d, %r10d              /* cc = 0 */
.L2c:
    imulq  $136, %r10, %rax
    leaq   (%r15,%rax), %rdx         /* entry base (right[cc]) */
    imulq  $56, %r10, %rax
    addq   $56, %rax
    addq   %r13, %rax                /* rax = q + 56cc + 56 (s0 base) */
    xorl   %r11d, %r11d              /* k = 0 */
.L2k:
    movq   %r11, %rcx
    shlq   $3, %rcx                  /* 8k */
    movsd  (%rax,%rcx), %xmm0        /* s0 */
    movsd  56(%rax,%rcx), %xmm1      /* s1 */
    movsd  112(%rax,%rcx), %xmm2     /* s2 */
    movsd  168(%rax,%rcx), %xmm3     /* s3 */
    movsd  224(%rax,%rcx), %xmm4     /* s4 */
    /* b1 */
    movsd  %xmm0, %xmm5
    addsd  %xmm1, %xmm1              /* 2s1 */
    subsd  %xmm1, %xmm5
    addsd  %xmm2, %xmm5              /* s0-2s1+s2 */
    mulsd  %xmm5, %xmm5
    mulsd  .L1312(%rip), %xmm5
    movsd  %xmm0, %xmm7
    addsd  %xmm1, %xmm1              /* 4s1 */
    subsd  %xmm1, %xmm7
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6              /* 2s2 */
    addsd  %xmm2, %xmm6              /* 3s2 */
    addsd  %xmm6, %xmm7              /* s0-4s1+3s2 */
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, (%rbp)             /* b1 */
    /* b2 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6              /* 2s2 */
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5              /* s1-2s2+s3 */
    mulsd  %xmm5, %xmm5
    mulsd  .L1312(%rip), %xmm5
    movsd  %xmm1, %xmm7
    subsd  %xmm3, %xmm7              /* s1-s3 */
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, 8(%rbp)            /* b2 */
    /* b3 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6              /* 2s3 */
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5              /* s2-2s3+s4 */
    mulsd  %xmm5, %xmm5
    mulsd  .L1312(%rip), %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm2, %xmm6              /* 3s2 */
    movsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7              /* 4s3 */
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6              /* 3s2-4s3+s4 */
    mulsd  %xmm6, %xmm6
    mulsd  .Lquart(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 16(%rbp)           /* b3 */
    /* c1,c2,c3 = 1 + tau/(bk+1e-36) */
    movsd  (%rbp), %xmm5
    subsd  16(%rbp), %xmm5
    andpd  .Labs(%rip), %xmm5        /* tau (kept in xmm5) */
    movsd  8(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 32(%rbp)           /* c1 */
    movsd  16(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 40(%rbp)           /* c2 */
    movsd  (%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    divsd  %xmm6, %xmm5
    addsd  .Lone(%rip), %xmm5
    movsd  %xmm5, 48(%rbp)           /* c3 */
    /* right-biased interpolation, weights 0.1,0.6,0.3 */
    WENO_W .Lw01, .Lw06, .Lw03
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5              /* 2s0 */
    movsd  %xmm1, %xmm6
    mulsd  .Lseven(%rip), %xmm6      /* 7s1 */
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6     /* 11s2 */
    addsd  %xmm6, %xmm5
    mulsd  96(%rbp), %xmm5           /* w1*T1 */
    movsd  %xmm2, %xmm6
    mulsd  .Lfive(%rip), %xmm6       /* 5s2 */
    movsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7              /* 2s3 */
    addsd  %xmm7, %xmm6
    subsd  %xmm1, %xmm6              /* -s1+5s2+2s3 */
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6              /* 2s2 */
    movsd  %xmm3, %xmm7
    mulsd  .Lfive(%rip), %xmm7       /* 5s3 */
    addsd  %xmm7, %xmm6
    subsd  %xmm4, %xmm6              /* 2s2+5s3-s4 */
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    mulsd  .Lsix(%rip), %xmm5
    movsd  %xmm5, 80(%rbp)           /* r */
    /* left-biased interpolation, weights 0.3,0.6,0.1 */
    WENO_W .Lw03, .Lw06, .Lw01
    movsd  %xmm1, %xmm5
    mulsd  .Lfive(%rip), %xmm5       /* 5s1 */
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7              /* 2s2 */
    addsd  %xmm7, %xmm5
    subsd  %xmm0, %xmm5              /* -s0+5s1+2s2 */
    mulsd  96(%rbp), %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6              /* 2s1 */
    movsd  %xmm2, %xmm7
    mulsd  .Lfive(%rip), %xmm7       /* 5s2 */
    addsd  %xmm7, %xmm6
    subsd  %xmm3, %xmm6              /* 2s1+5s2-s3 */
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6     /* 11s2 */
    movsd  %xmm3, %xmm7
    mulsd  .Lseven(%rip), %xmm7      /* 7s3 */
    subsd  %xmm7, %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm4, %xmm7              /* 2s4 */
    addsd  %xmm7, %xmm6              /* 11s2-7s3+2s4 */
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    mulsd  .Lsix(%rip), %xmm5
    movsd  %xmm5, 88(%rbp)           /* l */
    /* flattening blend */
    movsd  128(%rdx), %xmm5          /* flat[cc] */
    movsd  .Lone(%rip), %xmm6
    subsd  %xmm5, %xmm6              /* 1-flat */
    mulsd  %xmm2, %xmm6              /* (1-flat)*s2 */
    mulsd  80(%rbp), %xmm5           /* flat*r */
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 80(%rbp)
    movsd  128(%rdx), %xmm5
    movsd  .Lone(%rip), %xmm6
    subsd  %xmm5, %xmm6
    mulsd  %xmm2, %xmm6
    mulsd  88(%rbp), %xmm5
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 88(%rbp)
    /* limiter */
    movsd  80(%rbp), %xmm5
    subsd  %xmm2, %xmm5              /* r-s2 */
    movsd  %xmm2, %xmm6
    subsd  88(%rbp), %xmm6           /* s2-l */
    mulsd  %xmm6, %xmm5
    movsd  .Lzero(%rip), %xmm6
    comisd  %xmm6, %xmm5
    ja     3f
    movsd  %xmm2, %xmm5
    movsd  %xmm5, 80(%rbp)           /* r = s2 */
    movsd  %xmm5, 88(%rbp)           /* l = s2 */
3:
    movsd  80(%rbp), %xmm5
    movsd  %xmm5, (%rdx,%r11,8)      /* right[cc][k] */
    movsd  88(%rbp), %xmm5
    movsd  %xmm5, 64(%rdx,%r11,8)    /* left[cc][k] */
    incq   %r11
    cmpq   $7, %r11
    jl     .L2k
    /* clamp rho and p in right[cc] and left[cc] */
    movsd  (%rdx), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, (%rdx)
    movsd  32(%rdx), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 32(%rdx)
    movsd  64(%rdx), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, 64(%rdx)
    movsd  96(%rdx), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 96(%rdx)
    incq   %r10
    leaq   1(%r12), %rcx
    cmpq   %rcx, %r10
    jle    .L2c

/* ---------- 3. Riemann flux ---------- */
    xorl   %r10d, %r10d              /* f = 0 */
.Lface:
    leaq   (%r10,%r10,4), %rdi       /* 5f for flux addressing */
    imulq  $136, %r10, %rax
    leaq   (%r15,%rax), %rcx         /* &right[f-1] (entry index f) */
    leaq   200(%rcx), %rdx           /* &left[f] (entry index f+1, +64) */
    movsd  (%rcx), %xmm0
    movsd  %xmm0, 160(%rbp)          /* rhoL */
    movsd  8(%rcx), %xmm0
    movsd  %xmm0, 168(%rbp)          /* uL */
    movsd  16(%rcx), %xmm0
    movsd  %xmm0, 176(%rbp)          /* vL */
    movsd  24(%rcx), %xmm0
    movsd  %xmm0, 184(%rbp)          /* wL */
    movsd  32(%rcx), %xmm0
    movsd  %xmm0, 192(%rbp)          /* pL */
    movsd  40(%rcx), %xmm0
    movsd  %xmm0, 200(%rbp)          /* gL */
    movsd  48(%rcx), %xmm0
    movsd  %xmm0, 208(%rbp)          /* reL */
    movsd  (%rdx), %xmm0
    movsd  %xmm0, 216(%rbp)          /* rhoR */
    movsd  8(%rdx), %xmm0
    movsd  %xmm0, 224(%rbp)          /* uR */
    movsd  16(%rdx), %xmm0
    movsd  %xmm0, 232(%rbp)          /* vR */
    movsd  24(%rdx), %xmm0
    movsd  %xmm0, 240(%rbp)          /* wR */
    movsd  32(%rdx), %xmm0
    movsd  %xmm0, 248(%rbp)          /* pR */
    movsd  40(%rdx), %xmm0
    movsd  %xmm0, 256(%rbp)          /* gR */
    movsd  48(%rdx), %xmm0
    movsd  %xmm0, 264(%rbp)          /* reR */
    COMPUTE_UF 160, 336, 416, 320    /* U_L, F_L (EL at 320) */
    COMPUTE_UF 216, 376, 456, 328    /* U_R, F_R (ER at 328) */
    COMPC 200, 192, 160, 168, 272, 288   /* uL-cL -> 272, uL+cL -> 288 */
    COMPC 256, 248, 216, 224, 280, 296   /* uR-cR -> 280, uR+cR -> 296 */
    movsd  272(%rbp), %xmm0
    minsd  280(%rbp), %xmm0
    movsd  %xmm0, 304(%rbp)          /* SL */
    movsd  288(%rbp), %xmm0
    maxsd  296(%rbp), %xmm0
    movsd  %xmm0, 312(%rbp)          /* SR */
    /* zero-flux on tiny states */
    TINYTEST 160
    TINYTEST 192
    TINYTEST 216
    TINYTEST 248
    /* hybrid check */
    testq  %r9, %r9
    jz     .LcheckSL
    cmpq   $0, (%r14,%r10,8)         /* shock[f] (cell f-1) */
    jne    .Lhll
    cmpq   $0, 8(%r14,%r10,8)        /* shock[f+1] (cell f) */
    jne    .Lhll
.LcheckSL:
    movsd  304(%rbp), %xmm0
    comisd  .Lzero(%rip), %xmm0
    jae    .LuseFL                   /* SL >= 0 -> F_L */
    /* HLLC */
    movsd  216(%rbp), %xmm0
    mulsd  224(%rbp), %xmm0          /* rhoR*uR */
    movsd  312(%rbp), %xmm1
    subsd  224(%rbp), %xmm1          /* SR-uR */
    mulsd  %xmm1, %xmm0              /* rhoR*uR*(SR-uR) */
    movsd  160(%rbp), %xmm2
    mulsd  168(%rbp), %xmm2          /* rhoL*uL */
    movsd  304(%rbp), %xmm3
    subsd  168(%rbp), %xmm3          /* SL-uL */
    mulsd  %xmm3, %xmm2              /* rhoL*uL*(SL-uL) */
    subsd  %xmm2, %xmm0
    addsd  192(%rbp), %xmm0
    subsd  248(%rbp), %xmm0          /* numerator */
    movsd  312(%rbp), %xmm4
    subsd  224(%rbp), %xmm4
    mulsd  216(%rbp), %xmm4          /* rhoR*(SR-uR) */
    movsd  304(%rbp), %xmm5
    subsd  168(%rbp), %xmm5
    mulsd  160(%rbp), %xmm5          /* rhoL*(SL-uL) : kept */
    subsd  %xmm5, %xmm4
    divsd  %xmm4, %xmm0              /* qs */
    movsd  160(%rbp), %xmm6
    mulsd  %xmm5, %xmm6              /* rhoL*(SL-uL) */
    movsd  %xmm0, %xmm7
    subsd  168(%rbp), %xmm7          /* qs-uL */
    mulsd  %xmm6, %xmm7
    addsd  192(%rbp), %xmm7          /* ps */
    movsd  %xmm0, 536(%rbp)          /* qs */
    movsd  %xmm7, 544(%rbp)          /* ps */
    /* choose star state */
    movsd  .Lzero(%rip), %xmm6
    comisd  %xmm6, %xmm0
    jb     .LtryR
    leaq   160(%rbp), %rcx           /* K = L */
    leaq   336(%rbp), %r8
    movsd  304(%rbp), %xmm1          /* S = SL */
    movsd  %xmm1, 552(%rbp)
    jmp    .Lhllccore
.LtryR:
    movsd  312(%rbp), %xmm1
    comisd  .Lzero(%rip), %xmm1
    jb     .LuseFR                   /* SR < 0 -> F_R */
    leaq   216(%rbp), %rcx           /* K = R */
    leaq   376(%rbp), %r8
    movsd  %xmm1, 552(%rbp)          /* S = SR */
.Lhllccore:
    movsd  552(%rbp), %xmm3          /* S */
    movsd  %xmm3, %xmm2
    subsd  %xmm0, %xmm2              /* d = S - qs */
    movsd  %xmm3, %xmm4
    subsd  8(%rcx), %xmm4            /* S-uK */
    divsd  %xmm2, %xmm4              /* (S-uK)/d */
    movsd  (%rcx), %xmm5
    mulsd  %xmm4, %xmm5              /* x0 = rhoK*(S-uK)/d */
    /* F0 */
    movsd  %xmm5, %xmm6
    subsd  (%rcx), %xmm6             /* Us0-U0 */
    mulsd  %xmm3, %xmm6
    addsd  80(%r8), %xmm6
    movsd  %xmm6, 496(%rbp)
    /* F1 : Us1 = x0*qs, U1 = rho*u */
    movsd  %xmm5, %xmm6
    mulsd  %xmm0, %xmm6
    movsd  (%rcx), %xmm7
    mulsd  8(%rcx), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  88(%r8), %xmm6
    movsd  %xmm6, 504(%rbp)
    /* F2 : Us2 = x0*v, U2 = rho*v */
    movsd  %xmm5, %xmm6
    mulsd  16(%rcx), %xmm6
    movsd  (%rcx), %xmm7
    mulsd  16(%rcx), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  96(%r8), %xmm6
    movsd  %xmm6, 512(%rbp)
    /* F3 : Us3 = x0*w, U3 = rho*w */
    movsd  %xmm5, %xmm6
    mulsd  24(%rcx), %xmm6
    movsd  (%rcx), %xmm7
    mulsd  24(%rcx), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  104(%r8), %xmm6
    movsd  %xmm6, 520(%rbp)
    /* F4 : Us4 = (E*(S-u) + ps*qs - p*u)/d, U4 = E */
    movsd  32(%r8), %xmm5
    movsd  %xmm3, %xmm6
    subsd  8(%rcx), %xmm6            /* S-u */
    mulsd  %xmm6, %xmm5              /* E*(S-u) */
    movsd  544(%rbp), %xmm6
    mulsd  %xmm0, %xmm6              /* ps*qs */
    addsd  %xmm6, %xmm5
    movsd  32(%rcx), %xmm6
    mulsd  8(%rcx), %xmm6            /* p*u */
    subsd  %xmm6, %xmm5
    divsd  %xmm2, %xmm5              /* Us4 */
    subsd  32(%r8), %xmm5            /* -U4 */
    mulsd  %xmm3, %xmm5
    addsd  112(%r8), %xmm5
    movsd  %xmm5, 528(%rbp)
    jmp    .Lvisc
.Lhll:
    movsd  304(%rbp), %xmm0
    comisd  .Lzero(%rip), %xmm0
    ja     .LuseFL                   /* SL > 0 -> F_L */
    movsd  312(%rbp), %xmm0
    comisd  .Lzero(%rip), %xmm0
    jb     .LuseFR                   /* SR < 0 -> F_R */
    HLLFACE 0
    HLLFACE 8
    HLLFACE 16
    HLLFACE 24
    HLLFACE 32
    jmp    .Lvisc
.LzeroF:
    movq   $0, 496(%rbp)
    movq   $0, 504(%rbp)
    movq   $0, 512(%rbp)
    movq   $0, 520(%rbp)
    movq   $0, 528(%rbp)
    jmp    .Lvisc
.LuseFL:
    COPY5 416, 496
    jmp    .Lvisc
.LuseFR:
    COPY5 456, 496
    /* fall through */

/* ---------- 4. artificial viscosity ---------- */
.Lvisc:
    imulq  $56, %r10, %rax
    leaq   (%r13,%rax), %rcx
    addq   $168, %rcx                /* cell A = f-1 base */
    movsd  8(%rcx), %xmm0
    subsd  64(%rcx), %xmm0           /* uA - uB */
    movsd  .Lzero(%rip), %xmm1
    maxsd  %xmm1, %xmm0
    mulsd  %xmm11, %xmm0             /* nu = cvisc*max(uA-uB,0) */
    /* v0: rhoA - rhoB */
    movsd  (%rcx), %xmm1
    subsd  56(%rcx), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  496(%rbp), %xmm1
    movsd  %xmm1, (%rbx,%rdi,8)
    /* v1: rhoA*uA - rhoB*uB */
    movsd  (%rcx), %xmm1
    mulsd  8(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  64(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  504(%rbp), %xmm1
    movsd  %xmm1, 8(%rbx,%rdi,8)
    /* v2: rhoA*vA - rhoB*vB */
    movsd  (%rcx), %xmm1
    mulsd  16(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  72(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  512(%rbp), %xmm1
    movsd  %xmm1, 16(%rbx,%rdi,8)
    /* v3: rhoA*wA - rhoB*wB */
    movsd  (%rcx), %xmm1
    mulsd  24(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  80(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  520(%rbp), %xmm1
    movsd  %xmm1, 24(%rbx,%rdi,8)
    /* v4: 0.5*rho*ke + re for both cells */
    movsd  8(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  16(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  24(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  .Lhalf(%rip), %xmm1
    mulsd  (%rcx), %xmm1
    addsd  48(%rcx), %xmm1           /* CA4 */
    movsd  64(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  72(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    movsd  80(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    mulsd  .Lhalf(%rip), %xmm2
    mulsd  56(%rcx), %xmm2
    addsd  104(%rcx), %xmm2          /* CB4 */
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  528(%rbp), %xmm1
    movsd  %xmm1, 32(%rbx,%rdi,8)
    incq   %r10
    cmpq   %r12, %r10
    jle    .Lface

    /* epilogue */
    movq   %r12, %rax
    addq   $2, %rax
    imulq  $136, %rax, %rax
    addq   $639, %rax
    andq   $-64, %rax
    addq   %rax, %rsp
    addq   $56, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size spark_faceflux, .-spark_faceflux
