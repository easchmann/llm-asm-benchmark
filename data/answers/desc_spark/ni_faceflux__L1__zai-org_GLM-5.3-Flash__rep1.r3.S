/*  ni_faceflux
 *
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 *  System V AMD64 :  n=rdi  q=rsi  shock=rdx  hybrid=rcx  flux=r8
 *                    tiny=xmm0 smalldens=xmm1 smallpres=xmm2 cvisc=xmm3
 *
 *  Stack frame (below rsp after sub):
 *      flat   : (n+2) doubles                    at rsp + 0
 *      left   : (n+2) rows of 7 doubles          at rsp + (n+2)*8
 *      right  : (n+2) rows of 7 doubles          at rsp + (n+2)*64
 *      scratch: U_L U_R F_L F_R (4 x 5 doubles)  at rsp + (n+2)*120
 *      scalars: tiny smalldens smallpres cvisc hybrid   (+160..+192)
 */

    .text
    .p2align 4
    .globl ni_faceflux
    .type  ni_faceflux, @function
ni_faceflux:
    pushq  %rbp
    movq   %rsp, %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   %rdi, %r12              /* n      */
    movq   %rsi, %r13              /* q      */
    movq   %rdx, %r14              /* shock  */
    movq   %r8,  %r15              /* flux   */
    movq   %rcx, %rdi              /* stash hybrid in rdi */

    /* frame size = (n+2)*120 + 208 (scratch 160 + scalars 48) */
    movq   %r12, %rax
    addq   $2, %rax
    shlq   $3, %rax                /* (n+2)*8  */
    movq   %rax, %rcx              /* keep (n+2)*8 */
    imulq  $15, %rax, %rax         /* (n+2)*120 */
    movq   %rax, %rbp              /* rbp = scratch offset base */
    leaq   208(%rax), %rax
    subq   %rax, %rsp

    movq   %rdi, 192(%rsp,%rbp)    /* hybrid */
    movsd  %xmm0, 160(%rsp,%rbp)   /* tiny      */
    movsd  %xmm1, 168(%rsp,%rbp)   /* smalldens */
    movsd  %xmm2, 176(%rsp,%rbp)   /* smallpres */
    movsd  %xmm3, 184(%rsp,%rbp)   /* cvisc     */

    leaq   (%rsp,%rcx), %r11       /* left  base */
    shlq   $3, %rcx                /* (n+2)*64   */
    leaq   (%rsp,%rcx), %r9        /* right base */
    movq   %rsp, %r10              /* flat  base */
    leaq   1(%r12), %rbx           /* loop limit = n+1 */

/* ------------------------------------------------------------------ */
/* 1. flattening coefficients for cells c = -1 .. n  (i = c+1)         */
/* ------------------------------------------------------------------ */
    xorl   %esi, %esi
.Lflat:
    imulq  $56, %rsi, %rcx
    leaq   32(%r13,%rcx), %rax     /* &q[7i+4] : p of cell c-2 */
    /* d1 = |p[c+1] - p[c-1]| */
    movsd  168(%rax), %xmm5
    subsd  56(%rax), %xmm5
    andpd  .LCabs(%rip), %xmm5
    /* d2 = |p[c+2] - p[c-2]| */
    movsd  224(%rax), %xmm6
    subsd  (%rax), %xmm6
    andpd  .LCabs(%rip), %xmm6
    /* b = d1 / max(d2,1e-99) */
    movsd  .LC1em99(%rip), %xmm7
    maxsd  %xmm6, %xmm7
    movsd  %xmm5, %xmm0
    divsd  %xmm7, %xmm0            /* b */
    /* z = d1 / (gamma[c]*p[c]) */
    movsd  120(%rax), %xmm1        /* gamma[c] */
    mulsd  112(%rax), %xmm1        /* gamma*p  */
    movsd  %xmm5, %xmm2
    divsd  %xmm1, %xmm2            /* z */
    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd  .LCp85(%rip), %xmm3
    subsd  %xmm0, %xmm3
    divsd  .LCp10(%rip), %xmm3
    minsd  .LCone(%rip), %xmm3
    maxsd  .LCzero(%rip), %xmm3
    /* g = 1 ; if u[c+1] < u[c] : g = max(a, min(1,(0.75-z)/0.50)) */
    movsd  .LCone(%rip), %xmm4
    movsd  144(%rax), %xmm8        /* u[c+1] */
    movsd  88(%rax), %xmm9         /* u[c]   */
    comisd %xmm9, %xmm8
    jae    .Lfskip
    movsd  .LCp75(%rip), %xmm8
    subsd  %xmm2, %xmm8
    divsd  .LCp50(%rip), %xmm8
    minsd  .LCone(%rip), %xmm8
    maxsd  %xmm3, %xmm8
    movsd  %xmm8, %xmm4
.Lfskip:
    minsd  .LCone(%rip), %xmm4     /* flat = min(1,g) */
    movsd  %xmm4, (%r10,%rsi,8)
    incq   %rsi
    cmpq   %rbx, %rsi
    jle    .Lflat

/* ------------------------------------------------------------------ */
/* 2. WENO face states for cells c = -1 .. n (i = c+1)                 */
/* ------------------------------------------------------------------ */
    xorl   %esi, %esi
.Lcell:
    imulq  $56, %rsi, %rcx
    leaq   (%r13,%rcx), %rax       /* q + 56*i : cell c-2 base */
    leaq   (%r11,%rcx), %rdi       /* left  row base           */
    leaq   (%r9,%rcx),  %r8        /* right row base           */
    xorl   %edx, %edx              /* k = 0 */
.Lk:
    movsd  (%rax,%rdx,8), %xmm0
    movsd  56(%rax,%rdx,8), %xmm1
    movsd  112(%rax,%rdx,8), %xmm2
    movsd  168(%rax,%rdx,8), %xmm3
    movsd  224(%rax,%rdx,8), %xmm4

    /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd  %xmm0, %xmm5
    addsd  %xmm5, %xmm5
    movsd  %xmm1, %xmm6
    mulsd  .LCseven(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .LCeleven(%rip), %xmm6
    addsd  %xmm6, %xmm5
    divsd  .LCsix(%rip), %xmm5
    /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd  %xmm2, %xmm6
    mulsd  .LCfive(%rip), %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm1, %xmm6
    divsd  .LCsix(%rip), %xmm6
    /* R3 = (2 s2 + 5 s3 - s4)/6 */
    movsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm7
    movsd  %xmm3, %xmm8
    mulsd  .LCfive(%rip), %xmm8
    addsd  %xmm8, %xmm7
    subsd  %xmm4, %xmm7
    divsd  .LCsix(%rip), %xmm7
    /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd  %xmm1, %xmm8
    mulsd  .LCfive(%rip), %xmm8
    movsd  %xmm2, %xmm9
    addsd  %xmm9, %xmm9
    addsd  %xmm9, %xmm8
    subsd  %xmm0, %xmm8
    divsd  .LCsix(%rip), %xmm8
    /* L2 = (2 s1 + 5 s2 - s3)/6 */
    movsd  %xmm2, %xmm9
    mulsd  .LCfive(%rip), %xmm9
    movsd  %xmm1, %xmm10
    addsd  %xmm10, %xmm10
    addsd  %xmm10, %xmm9
    subsd  %xmm3, %xmm9
    divsd  .LCsix(%rip), %xmm9
    /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd  %xmm2, %xmm10
    mulsd  .LCeleven(%rip), %xmm10
    movsd  %xmm3, %xmm11
    mulsd  .LCseven(%rip), %xmm11
    subsd  %xmm11, %xmm10
    movsd  %xmm4, %xmm11
    addsd  %xmm11, %xmm11
    addsd  %xmm11, %xmm10
    divsd  .LCsix(%rip), %xmm10

    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd  %xmm1, %xmm11
    addsd  %xmm11, %xmm11
    movsd  %xmm0, %xmm12
    subsd  %xmm11, %xmm12
    addsd  %xmm2, %xmm12
    mulsd  %xmm12, %xmm12
    movsd  %xmm1, %xmm13
    mulsd  .LCfour(%rip), %xmm13
    movsd  %xmm0, %xmm14
    subsd  %xmm13, %xmm14
    movsd  %xmm2, %xmm13
    mulsd  .LCthree(%rip), %xmm13
    addsd  %xmm13, %xmm14
    mulsd  %xmm14, %xmm14
    mulsd  .LCp25(%rip), %xmm14
    mulsd  .LC1312(%rip), %xmm12
    addsd  %xmm14, %xmm12
    movsd  %xmm12, %xmm15          /* b1 */
    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd  %xmm2, %xmm11
    addsd  %xmm11, %xmm11
    movsd  %xmm1, %xmm12
    subsd  %xmm11, %xmm12
    addsd  %xmm3, %xmm12
    mulsd  %xmm12, %xmm12
    movsd  %xmm1, %xmm13
    subsd  %xmm3, %xmm13
    mulsd  %xmm13, %xmm13
    mulsd  .LCp25(%rip), %xmm13
    mulsd  .LC1312(%rip), %xmm12
    addsd  %xmm13, %xmm12          /* b2 */
    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd  %xmm3, %xmm11
    addsd  %xmm11, %xmm11
    movsd  %xmm2, %xmm14
    subsd  %xmm11, %xmm14
    addsd  %xmm4, %xmm14
    mulsd  %xmm14, %xmm14
    movsd  %xmm3, %xmm11
    mulsd  .LCfour(%rip), %xmm11
    movsd  %xmm2, %xmm0
    mulsd  .LCthree(%rip), %xmm0
    subsd  %xmm11, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  .LCp25(%rip), %xmm0
    mulsd  .LC1312(%rip), %xmm14
    addsd  %xmm14, %xmm0           /* b3 */
    /* tau = |b1-b3| ; ck = 1 + tau/(bk+1e-36) for k = 1, 2, 3 */
    movsd  %xmm15, %xmm14
    subsd  %xmm0, %xmm14
    andpd  .LCabs(%rip), %xmm14    /* tau */
    movsd  %xmm15, %xmm1
    addsd  .LC1em36(%rip), %xmm1
    movsd  %xmm14, %xmm11
    divsd  %xmm1, %xmm11
    addsd  .LCone(%rip), %xmm11    /* c1 */
    movsd  %xmm12, %xmm1
    addsd  .LC1em36(%rip), %xmm1
    movsd  %xmm14, %xmm12
    divsd  %xmm1, %xmm12
    addsd  .LCone(%rip), %xmm12    /* c2 */
    movsd  %xmm0, %xmm1
    addsd  .LC1em36(%rip), %xmm1
    movsd  %xmm14, %xmm13
    divsd  %xmm1, %xmm13
    addsd  .LCone(%rip), %xmm13    /* c3 */

    /* left state: weights (0.3,0.6,0.1) */
    movsd  %xmm11, %xmm14
    mulsd  .LCp3(%rip), %xmm14
    movsd  %xmm12, %xmm15
    mulsd  .LCp6(%rip), %xmm15
    movsd  %xmm13, %xmm0
    mulsd  .LCp1(%rip), %xmm0
    movsd  %xmm14, %xmm1
    addsd  %xmm15, %xmm1
    addsd  %xmm0, %xmm1
    divsd  %xmm1, %xmm14
    divsd  %xmm1, %xmm15
    divsd  %xmm1, %xmm0
    movsd  %xmm14, %xmm4
    mulsd  %xmm8, %xmm4
    movsd  %xmm15, %xmm3
    mulsd  %xmm9, %xmm3
    addsd  %xmm3, %xmm4
    movsd  %xmm0, %xmm3
    mulsd  %xmm10, %xmm3
    addsd  %xmm3, %xmm4            /* raw l */

    /* right state: weights (0.1,0.6,0.3) */
    movsd  %xmm11, %xmm14
    mulsd  .LCp1(%rip), %xmm14
    movsd  %xmm12, %xmm15
    mulsd  .LCp6(%rip), %xmm15
    movsd  %xmm13, %xmm0
    mulsd  .LCp3(%rip), %xmm0
    movsd  %xmm14, %xmm1
    addsd  %xmm15, %xmm1
    addsd  %xmm0, %xmm1
    divsd  %xmm1, %xmm14
    divsd  %xmm1, %xmm15
    divsd  %xmm1, %xmm0
    movsd  %xmm14, %xmm3
    mulsd  %xmm5, %xmm3
    movsd  %xmm15, %xmm1
    mulsd  %xmm6, %xmm1
    addsd  %xmm1, %xmm3
    movsd  %xmm0, %xmm1
    mulsd  %xmm7, %xmm1
    addsd  %xmm1, %xmm3            /* raw r */

    /* blend with flat coefficient toward s2 */
    movsd  (%r10,%rsi,8), %xmm14   /* flat[c] */
    movsd  .LCone(%rip), %xmm0
    subsd  %xmm14, %xmm0           /* 1-f */
    mulsd  %xmm14, %xmm4           /* f*l */
    movsd  %xmm0, %xmm15
    mulsd  %xmm2, %xmm15
    addsd  %xmm15, %xmm4           /* l */
    mulsd  %xmm14, %xmm3           /* f*r */
    movsd  %xmm0, %xmm15
    mulsd  %xmm2, %xmm15
    addsd  %xmm15, %xmm3           /* r */
    /* limiter: if (r-s2)*(s2-l) <= 0 -> l = r = s2 */
    movsd  %xmm3, %xmm14
    subsd  %xmm2, %xmm14           /* r - s2 */
    movsd  %xmm2, %xmm15
    subsd  %xmm4, %xmm15           /* s2 - l */
    mulsd  %xmm15, %xmm14
    xorpd  %xmm0, %xmm0
    comisd %xmm0, %xmm14
    jbe    .Lklim
    jmp    .Lkstore
.Lklim:
    movsd  %xmm2, %xmm4
    movsd  %xmm2, %xmm3
.Lkstore:
    movsd  %xmm4, (%rdi,%rdx,8)
    movsd  %xmm3, (%r8,%rdx,8)
    incq   %rdx
    cmpq   $6, %rdx
    jle    .Lk

    /* clamp left[c] and right[c]: rho, p */
    movsd  168(%rsp,%rbp), %xmm0
    movsd  (%rdi), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, (%rdi)
    movsd  (%r8), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, (%r8)
    movsd  176(%rsp,%rbp), %xmm0
    movsd  32(%rdi), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, 32(%rdi)
    movsd  32(%r8), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, 32(%r8)

    incq   %rsi
    cmpq   %rbx, %rsi
    jle    .Lcell

/* ------------------------------------------------------------------ */
/* 3./4. Riemann flux + artificial viscosity for faces f = 0 .. n      */
/* ------------------------------------------------------------------ */
    xorl   %esi, %esi
.Lface:
    imulq  $56, %rsi, %rcx
    leaq   (%r9,%rcx),  %rax       /* L = right[f-1] = right row f   */
    leaq   56(%r11,%rcx), %rdi     /* R = left[f]    = left  row f+1 */
    imulq  $40, %rsi, %rdx
    leaq   (%r15,%rdx), %r8        /* flux destination of face f  */

    /* F = 0 if min(rho_L,rho_R,p_L,p_R) < tiny */
    movsd  (%rax), %xmm0
    minsd  (%rdi), %xmm0
    minsd  32(%rax), %xmm0
    minsd  32(%rdi), %xmm0
    comisd 160(%rsp,%rbp), %xmm0
    jb     .Lzero

    /* wave speeds */
    movsd  40(%rax), %xmm4
    mulsd  32(%rax), %xmm4
    divsd  (%rax), %xmm4
    sqrtsd %xmm4, %xmm4            /* c_L */
    movsd  8(%rax), %xmm8          /* u_L */
    movsd  %xmm8, %xmm6
    subsd  %xmm4, %xmm6            /* u_L - c_L */
    movsd  %xmm8, %xmm7
    addsd  %xmm4, %xmm7            /* u_L + c_L */
    movsd  40(%rdi), %xmm9
    mulsd  32(%rdi), %xmm9
    divsd  (%rdi), %xmm9
    sqrtsd %xmm9, %xmm9            /* c_R */
    movsd  8(%rdi), %xmm10         /* u_R */
    movsd  %xmm10, %xmm11
    subsd  %xmm9, %xmm11           /* u_R - c_R */
    movsd  %xmm10, %xmm12
    addsd  %xmm9, %xmm12           /* u_R + c_R */
    movsd  %xmm6, %xmm14
    minsd  %xmm11, %xmm14          /* SL */
    movsd  %xmm7, %xmm15
    maxsd  %xmm12, %xmm15          /* SR */

    /* U_L = conserved state of L */
    movsd  (%rax), %xmm0
    movsd  %xmm0, (%rsp,%rbp)
    movsd  %xmm0, %xmm1
    mulsd  8(%rax), %xmm1
    movsd  %xmm1, 8(%rsp,%rbp)
    movsd  %xmm0, %xmm2
    mulsd  16(%rax), %xmm2
    movsd  %xmm2, 16(%rsp,%rbp)
    movsd  %xmm0, %xmm3
    mulsd  24(%rax), %xmm3
    movsd  %xmm3, 24(%rsp,%rbp)
    movsd  8(%rax), %xmm4
    mulsd  %xmm4, %xmm4
    movsd  16(%rax), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    movsd  24(%rax), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    mulsd  %xmm0, %xmm4
    mulsd  .LChalf(%rip), %xmm4
    addsd  48(%rax), %xmm4
    movsd  %xmm4, 32(%rsp,%rbp)
    /* U_R = conserved state of R */
    movsd  (%rdi), %xmm0
    movsd  %xmm0, 40(%rsp,%rbp)
    movsd  %xmm0, %xmm1
    mulsd  8(%rdi), %xmm1
    movsd  %xmm1, 48(%rsp,%rbp)
    movsd  %xmm0, %xmm2
    mulsd  16(%rdi), %xmm2
    movsd  %xmm2, 56(%rsp,%rbp)
    movsd  %xmm0, %xmm3
    mulsd  24(%rdi), %xmm3
    movsd  %xmm3, 64(%rsp,%rbp)
    movsd  8(%rdi), %xmm4
    mulsd  %xmm4, %xmm4
    movsd  16(%rdi), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    movsd  24(%rdi), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    mulsd  %xmm0, %xmm4
    mulsd  .LChalf(%rip), %xmm4
    addsd  48(%rdi), %xmm4
    movsd  %xmm4, 72(%rsp,%rbp)

    /* F_L physical flux of L */
    movsd  (%rsp,%rbp), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, 80(%rsp,%rbp)
    movsd  8(%rsp,%rbp), %xmm1
    mulsd  8(%rax), %xmm1
    addsd  32(%rax), %xmm1
    movsd  %xmm1, 88(%rsp,%rbp)
    movsd  16(%rsp,%rbp), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, 96(%rsp,%rbp)
    movsd  24(%rsp,%rbp), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, 104(%rsp,%rbp)
    movsd  32(%rsp,%rbp), %xmm0
    addsd  32(%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, 112(%rsp,%rbp)
    /* F_R physical flux of R */
    movsd  40(%rsp,%rbp), %xmm0
    mulsd  8(%rdi), %xmm0
    movsd  %xmm0, 120(%rsp,%rbp)
    movsd  48(%rsp,%rbp), %xmm1
    mulsd  8(%rdi), %xmm1
    addsd  32(%rdi), %xmm1
    movsd  %xmm1, 128(%rsp,%rbp)
    movsd  56(%rsp,%rbp), %xmm0
    mulsd  8(%rdi), %xmm0
    movsd  %xmm0, 136(%rsp,%rbp)
    movsd  64(%rsp,%rbp), %xmm0
    mulsd  8(%rdi), %xmm0
    movsd  %xmm0, 144(%rsp,%rbp)
    movsd  72(%rsp,%rbp), %xmm0
    addsd  32(%rdi), %xmm0
    mulsd  8(%rdi), %xmm0
    movsd  %xmm0, 152(%rsp,%rbp)

    /* branch selection: hybrid && (shock[f] || shock[f+1]) */
    cmpq   $0, 192(%rsp,%rbp)
    je     .Lstd
    movq   (%r14,%rsi,8), %rdx
    testq  %rdx, %rdx
    jne    .Lhyb
    movq   8(%r14,%rsi,8), %rdx
    testq  %rdx, %rdx
    jne    .Lhyb
.Lstd:
    xorpd  %xmm13, %xmm13
    comisd %xmm13, %xmm14          /* SL >= 0 ? */
    jae    .LtakeL
    comisd %xmm13, %xmm15          /* SR < 0 ?  */
    jb     .LtakeR
    jmp    .Lhllc
.Lhyb:
    xorpd  %xmm13, %xmm13
    comisd %xmm13, %xmm14          /* SL > 0 (strict) ? */
    ja     .LtakeL
    comisd %xmm13, %xmm15          /* SR < 0 ? */
    jb     .LtakeR
    jmp    .Lhll                   /* hybrid shock case uses HLL average */
    /* ---------------- HLLC ---------------- */
.Lhllc:
    movsd  %xmm14, %xmm4
    subsd  8(%rax), %xmm4
    mulsd  (%rax), %xmm4           /* lm = rho_L*(SL-u_L) */
    movsd  %xmm15, %xmm5
    subsd  8(%rdi), %xmm5
    mulsd  (%rdi), %xmm5           /* rm = rho_R*(SR-u_R) */
    movsd  %xmm5, %xmm6
    mulsd  8(%rdi), %xmm6          /* rm*u_R */
    movsd  %xmm4, %xmm7
    mulsd  8(%rax), %xmm7          /* lm*u_L */
    subsd  %xmm7, %xmm6
    movsd  32(%rax), %xmm7
    subsd  32(%rdi), %xmm7         /* p_L - p_R */
    addsd  %xmm7, %xmm6
    movsd  %xmm5, %xmm7
    subsd  %xmm4, %xmm7            /* rm - lm */
    divsd  %xmm7, %xmm6            /* qs */
    movsd  %xmm6, %xmm7
    subsd  8(%rax), %xmm7
    mulsd  %xmm4, %xmm7
    addsd  32(%rax), %xmm7         /* ps */
    xorpd  %xmm8, %xmm8
    comisd %xmm8, %xmm6            /* qs >= 0 ? */
    jae    .LhllcL
    movq   %rdi, %rdx              /* K = R */
    movsd  %xmm15, %xmm9           /* S = SR */
    leaq   40(%rsp,%rbp), %rcx     /* U_K row */
    jmp    .Lhllcgo
.LhllcL:
    movq   %rax, %rdx              /* K = L */
    movsd  %xmm14, %xmm9           /* S = SL */
    leaq   (%rsp,%rbp), %rcx       /* U_K row */
.Lhllcgo:
    movsd  %xmm9, %xmm10
    subsd  8(%rdx), %xmm10         /* nk = S - u_K */
    movsd  %xmm9, %xmm11
    subsd  %xmm6, %xmm11           /* dk = S - qs */
    movsd  (%rdx), %xmm12
    mulsd  %xmm10, %xmm12
    divsd  %xmm11, %xmm12          /* Us0 = rho_K*nk/dk */
    movsd  %xmm12, %xmm13
    mulsd  %xmm6, %xmm13           /* Us1 = Us0*qs */
    movsd  16(%rcx), %xmm0
    mulsd  %xmm10, %xmm0
    divsd  %xmm11, %xmm0           /* Us2 */
    movsd  24(%rcx), %xmm1
    mulsd  %xmm10, %xmm1
    divsd  %xmm11, %xmm1           /* Us3 */
    movsd  32(%rcx), %xmm2
    mulsd  %xmm10, %xmm2
    movsd  %xmm7, %xmm3
    mulsd  %xmm6, %xmm3            /* ps*qs */
    addsd  %xmm3, %xmm2
    movsd  32(%rdx), %xmm3
    mulsd  8(%rdx), %xmm3          /* p_K*u_K */
    subsd  %xmm3, %xmm2
    divsd  %xmm11, %xmm2           /* Us4 */
    /* F[v] = F_K[v] + S*(Us[v]-U_K[v]) */
    movsd  %xmm12, %xmm3
    subsd  (%rcx), %xmm3
    mulsd  %xmm9, %xmm3
    addsd  80(%rcx), %xmm3
    movsd  %xmm3, (%r8)
    movsd  %xmm13, %xmm3
    subsd  8(%rcx), %xmm3
    mulsd  %xmm9, %xmm3
    addsd  88(%rcx), %xmm3
    movsd  %xmm3, 8(%r8)
    movsd  %xmm0, %xmm3
    subsd  16(%rcx), %xmm3
    mulsd  %xmm9, %xmm3
    addsd  96(%rcx), %xmm3
    movsd  %xmm3, 16(%r8)
    movsd  %xmm1, %xmm3
    subsd  24(%rcx), %xmm3
    mulsd  %xmm9, %xmm3
    addsd  104(%rcx), %xmm3
    movsd  %xmm3, 24(%r8)
    movsd  %xmm2, %xmm3
    subsd  32(%rcx), %xmm3
    mulsd  %xmm9, %xmm3
    addsd  112(%rcx), %xmm3
    movsd  %xmm3, 32(%r8)
    jmp    .Lvisc
    /* -------- hybrid HLL average -------- */
.Lhll:
    movsd  %xmm15, %xmm5
    subsd  %xmm14, %xmm5           /* SR - SL */
    movsd  80(%rsp,%rbp), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  120(%rsp,%rbp), %xmm1
    mulsd  %xmm14, %xmm1
    subsd  %xmm1, %xmm0
    movsd  40(%rsp,%rbp), %xmm1
    subsd  (%rsp,%rbp), %xmm1
    mulsd  %xmm15, %xmm1
    mulsd  %xmm14, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, (%r8)
    movsd  88(%rsp,%rbp), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  128(%rsp,%rbp), %xmm1
    mulsd  %xmm14, %xmm1
    subsd  %xmm1, %xmm0
    movsd  48(%rsp,%rbp), %xmm1
    subsd  8(%rsp,%rbp), %xmm1
    mulsd  %xmm15, %xmm1
    mulsd  %xmm14, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, 8(%r8)
    movsd  96(%rsp,%rbp), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  136(%rsp,%rbp), %xmm1
    mulsd  %xmm14, %xmm1
    subsd  %xmm1, %xmm0
    movsd  56(%rsp,%rbp), %xmm1
    subsd  16(%rsp,%rbp), %xmm1
    mulsd  %xmm15, %xmm1
    mulsd  %xmm14, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, 16(%r8)
    movsd  104(%rsp,%rbp), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  144(%rsp,%rbp), %xmm1
    mulsd  %xmm14, %xmm1
    subsd  %xmm1, %xmm0
    movsd  64(%rsp,%rbp), %xmm1
    subsd  24(%rsp,%rbp), %xmm1
    mulsd  %xmm15, %xmm1
    mulsd  %xmm14, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, 24(%r8)
    movsd  112(%rsp,%rbp), %xmm0
    mulsd  %xmm15, %xmm0
    movsd  152(%rsp,%rbp), %xmm1
    mulsd  %xmm14, %xmm1
    subsd  %xmm1, %xmm0
    movsd  72(%rsp,%rbp), %xmm1
    subsd  32(%rsp,%rbp), %xmm1
    mulsd  %xmm15, %xmm1
    mulsd  %xmm14, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, 32(%r8)
    jmp    .Lvisc
.LtakeL:
    movsd  80(%rsp,%rbp), %xmm0
    movsd  %xmm0, (%r8)
    movsd  88(%rsp,%rbp), %xmm0
    movsd  %xmm0, 8(%r8)
    movsd  96(%rsp,%rbp), %xmm0
    movsd  %xmm0, 16(%r8)
    movsd  104(%rsp,%rbp), %xmm0
    movsd  %xmm0, 24(%r8)
    movsd  112(%rsp,%rbp), %xmm0
    movsd  %xmm0, 32(%r8)
    jmp    .Lvisc
.LtakeR:
    movsd  120(%rsp,%rbp), %xmm0
    movsd  %xmm0, (%r8)
    movsd  128(%rsp,%rbp), %xmm0
    movsd  %xmm0, 8(%r8)
    movsd  136(%rsp,%rbp), %xmm0
    movsd  %xmm0, 16(%r8)
    movsd  144(%rsp,%rbp), %xmm0
    movsd  %xmm0, 24(%r8)
    movsd  152(%rsp,%rbp), %xmm0
    movsd  %xmm0, 32(%r8)
    jmp    .Lvisc
.Lzero:
    xorpd  %xmm0, %xmm0
    movsd  %xmm0, (%r8)
    movsd  %xmm0, 8(%r8)
    movsd  %xmm0, 16(%r8)
    movsd  %xmm0, 24(%r8)
    movsd  %xmm0, 32(%r8)
    /* fall through to viscosity */

/* -------- 4. artificial viscosity (cells f-1, f of q) -------- */
.Lvisc:
    movq   %rsi, %rcx
    imulq  $56, %rcx, %rcx         /* 56*f */
    movsd  184(%rsp,%rbp), %xmm0   /* cvisc */
    xorpd  %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je     .Lnextf
    movsd  120(%r13,%rcx), %xmm1   /* u_A */
    movsd  176(%r13,%rcx), %xmm2   /* u_B */
    subsd  %xmm2, %xmm1
    maxsd  .LCzero(%rip), %xmm1
    mulsd  %xmm1, %xmm0            /* nu = cvisc*max(u_A-u_B,0) */
    /* v0 : rho */
    movsd  112(%r13,%rcx), %xmm2
    subsd  168(%r13,%rcx), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  (%r8), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%r8)
    /* v1 : rho*u */
    movsd  112(%r13,%rcx), %xmm2
    mulsd  120(%r13,%rcx), %xmm2
    movsd  168(%r13,%rcx), %xmm4
    mulsd  176(%r13,%rcx), %xmm4
    subsd  %xmm4, %xmm2
    mulsd  %xmm0, %xmm2
    movsd  8(%r8), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, 8(%r8)
    /* v2 : rho*v */
    movsd  112(%r13,%rcx), %xmm2
    mulsd  128(%r13,%rcx), %xmm2
    movsd  168(%r13,%rcx), %xmm4
    mulsd  184(%r13,%rcx), %xmm4
    subsd  %xmm4, %xmm2
    mulsd  %xmm0, %xmm2
    movsd  16(%r8), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, 16(%r8)
    /* v3 : rho*w */
    movsd  112(%r13,%rcx), %xmm2
    mulsd  136(%r13,%rcx), %xmm2
    movsd  168(%r13,%rcx), %xmm4
    mulsd  192(%r13,%rcx), %xmm4
    subsd  %xmm4, %xmm2
    mulsd  %xmm0, %xmm2
    movsd  24(%r8), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, 24(%r8)
    /* v4 : 0.5*rho*(u^2+v^2+w^2) + re */
    movsd  120(%r13,%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  128(%r13,%rcx), %xmm4
    mulsd  %xmm4, %xmm4
    addsd  %xmm4, %xmm2
    movsd  136(%r13,%rcx), %xmm4
    mulsd  %xmm4, %xmm4
    addsd  %xmm4, %xmm2
    mulsd  112(%r13,%rcx), %xmm2
    mulsd  .LChalf(%rip), %xmm2
    addsd  160(%r13,%rcx), %xmm2   /* E_A */
    movsd  176(%r13,%rcx), %xmm4
    mulsd  %xmm4, %xmm4
    movsd  184(%r13,%rcx), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    movsd  192(%r13,%rcx), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    mulsd  168(%r13,%rcx), %xmm4
    mulsd  .LChalf(%rip), %xmm4
    addsd  216(%r13,%rcx), %xmm4   /* E_B */
    subsd  %xmm4, %xmm2
    mulsd  %xmm0, %xmm2
    movsd  32(%r8), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, 32(%r8)
.Lnextf:
    incq   %rsi
    cmpq   %r12, %rsi
    jle    .Lface

    /* epilogue */
    movq   %r12, %rax
    addq   $2, %rax
    shlq   $3, %rax
    imulq  $15, %rax, %rax
    addq   $208, %rax
    addq   %rax, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

/* ------------------------------------------------------------------ */
/* constants                                                          */
/* ------------------------------------------------------------------ */
    .section .rodata
    .balign 16
.LCabs:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC1em99:    .double 1e-99
.LC1em36:    .double 1e-36
.LCp85:      .double 0.85
.LCp10:      .double 0.10
.LCp75:      .double 0.75
.LCp50:      .double 0.50
.LCone:      .double 1.0
.LCzero:     .double 0.0
.LCsix:      .double 6.0
.LCseven:    .double 7.0
.LCeleven:   .double 11.0
.LCfive:     .double 5.0
.LCfour:     .double 4.0
.LCthree:    .double 3.0
.LC1312:     .double 1.0833333333333333   /* 13/12 */
.LCp25:      .double 0.25
.LCp1:       .double 0.1
.LCp6:       .double 0.6
.LCp3:       .double 0.3
.LChalf:     .double 0.5
