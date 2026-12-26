/*
 * ni_faceflux
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax).
 *
 * Local helper routines:
 *   .Lflattening : rdi = i                      -> xmm0 = f
 *   .Lreconstruct: rdi = i, xmm0 = f, r8 = qm, r9 = qp
 *   .Lcons       : rdi = q state (7 doubles), rsi = u (5 doubles)
 *   .Lphys       : rdi = q state, rsi = u, rdx = f (5 doubles)
 *   .Lstar       : rdi = q state, rsi = u, rdx = us,
 *                  xmm0 = bound, xmm1 = contact, xmm2 = pstar
 *   .Lriemann    : rdi = L (7), rsi = R (7), edx = hll, rcx = F (5)
 *
 * Persistent data lives in callee-saved registers and in %rbp-relative
 * stack slots (safe across internal calls).
 *
 * Stack layout (relative to %rbp):
 *   -688 prevp[7]   -632 qm[7]   -576 qp[7]
 *   -520 ul[5]      -480 ur[5]   -440 fl[5]  -400 fr[5]  -360 us[5]
 *   -320 ua[5]      -280 ub[5]
 *   -240 tiny  -232 smalldens  -224 smallpres  -216 cvisc  -208 hybrid
 *   -200 cp1 -192 cp2 -184 cp3 -176 cm1 -168 cm2 -160 cm3
 *   -152 f   -144 1-f
 *   -136 b1  -128 b2  -120 b3   -112 tau
 *   -104 sl   -96 sr
 *    -88 nu   -80 up
 */

        .text

        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $648, %rsp

        movq    %rsi, %r12              /* q         */
        movq    %r8,  %r13              /* flux      */
        movq    %rdx, %r14              /* shock     */
        movq    %rdi, %r15              /* n         */
        movq    %rcx, -208(%rbp)        /* hybrid    */
        movsd   %xmm0, -240(%rbp)       /* tiny      */
        movsd   %xmm1, -232(%rbp)       /* smalldens */
        movsd   %xmm2, -224(%rbp)       /* smallpres */
        movsd   %xmm3, -216(%rbp)       /* cvisc     */

        movq    $-1, %rbx               /* c = -1    */

.Lmainloop:
        cmpq    %r15, %rbx
        jg      .Lmaindone

        /* f = flattening(q, c) */
        movq    %rbx, %rdi
        call    .Lflattening                /* xmm0 = f          */

        /* reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
        movq    %rbx, %rdi
        leaq    -632(%rbp), %r8             /* qm                */
        leaq    -576(%rbp), %r9             /* qp                */
        call    .Lreconstruct

        testq   %rbx, %rbx
        jl      .Lnoflux

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        xorl    %edx, %edx
        movq    -208(%rbp), %rax
        testq   %rax, %rax
        jz      .Lhllready
        movq    (%r14,%rbx,8), %rax
        testq   %rax, %rax
        jnz     .Lhllone
        movq    8(%r14,%rbx,8), %rax
        testq   %rax, %rax
        jz      .Lhllready
.Lhllone:
        movl    $1, %edx
.Lhllready:
        /* F = flux + 5*c */
        leaq    (%rbx,%rbx,4), %rcx         /* 5*c               */
        leaq    (%r13,%rcx,8), %rcx         /* F                 */
        leaq    -688(%rbp), %rdi            /* prevp             */
        leaq    -632(%rbp), %rsi            /* qm                */
        call    .Lriemann

        /* ---- artificial viscosity ---- */
        movq    -216(%rbp), %rax            /* cvisc bits        */
        addq    %rax, %rax                  /* +/-0 -> 0         */
        jz      .Lnovisc

        leaq    (,%rbx,8), %rax
        subq    %rbx, %rax
        leaq    (,%rax,8), %rax
        leaq    168(%r12,%rax), %rax        /* b = &Q(c,0)       */
        movsd   -48(%rax), %xmm0            /* a[VELX] , a=&Q(c-1,0) */
        subsd   8(%rax), %xmm0              /* d = a[VELX]-b[VELX]   */
        maxsd   .LCzero(%rip), %xmm0        /* d > 0 ? d : 0         */
        mulsd   -216(%rbp), %xmm0           /* nu                    */
        movsd   %xmm0, -88(%rbp)

        leaq    -56(%rax), %rdi             /* a                     */
        leaq    -320(%rbp), %rsi            /* ua                    */
        call    .Lcons
        movq    %rax, %rdi                  /* b (rax untouched)     */
        leaq    -280(%rbp), %rsi            /* ub                    */
        call    .Lcons

        leaq    (%rbx,%rbx,4), %rcx
        leaq    (%r13,%rcx,8), %rcx         /* F                     */
        xorl    %edx, %edx
.Lviscloop:
        movsd   -320(%rbp,%rdx,8), %xmm0
        subsd   -280(%rbp,%rdx,8), %xmm0
        mulsd   -88(%rbp), %xmm0
        addsd   (%rcx,%rdx,8), %xmm0
        movsd   %xmm0, (%rcx,%rdx,8)
        incq    %rdx
        cmpq    $5, %rdx
        jl      .Lviscloop

.Lnovisc:
.Lnoflux:
        /* prevp = qp (7 doubles) */
        movups  -576(%rbp), %xmm0
        movups  %xmm0, -688(%rbp)
        movups  -560(%rbp), %xmm1
        movups  %xmm1, -672(%rbp)
        movups  -544(%rbp), %xmm2
        movups  %xmm2, -656(%rbp)
        movsd   -528(%rbp), %xmm3
        movsd   %xmm3, -640(%rbp)

        incq    %rbx
        jmp     .Lmainloop

.Lmaindone:
        addq    $648, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ------------------------------------------------------------------ */
/* flattening: rdi = i, r12 = q, result in xmm0                       */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lflattening:
        leaq    (,%rdi,8), %rax
        subq    %rdi, %rax
        leaq    (,%rax,8), %rax
        leaq    168(%r12,%rax), %rax        /* &Q(i,0)               */

        movsd   88(%rax), %xmm0             /* Q(i+1,PRES)           */
        subsd   -24(%rax), %xmm0            /* - Q(i-1,PRES)         */
        andpd   .LCabs(%rip), %xmm0         /* |dp|                  */
        movsd   %xmm0, %xmm6                /* dp                    */

        movsd   144(%rax), %xmm1            /* Q(i+2,PRES)           */
        subsd   -80(%rax), %xmm1            /* - Q(i-2,PRES)         */
        andpd   .LCabs(%rip), %xmm1         /* |dp2|                 */
        maxsd   .LC1em99(%rip), %xmm1       /* denom                 */
        divsd   %xmm1, %xmm0                /* b = dp / denom        */

        movsd   40(%rax), %xmm1             /* Q(i,GAMC)             */
        mulsd   32(%rax), %xmm1             /* * Q(i,PRES)           */
        divsd   %xmm1, %xmm6                /* z = dp / (gam*p)      */

        movsd   .LC085(%rip), %xmm1
        subsd   %xmm0, %xmm1                /* 0.85 - b              */
        divsd   .LC001(%rip), %xmm1         /* / 0.10                */
        movsd   .LC10(%rip), %xmm2
        minsd   %xmm2, %xmm1                /* a = min(a,1)          */
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1                /* a = max(a,0)          */

        movsd   .LC10(%rip), %xmm0          /* f = 1.0               */
        movsd   64(%rax), %xmm2             /* Q(i+1,VELX)           */
        ucomisd 8(%rax), %xmm2             /* vs Q(i,VELX)          */
        jp      .Lflatend
        jae     .Lflatend

        movsd   .LC075(%rip), %xmm3
        subsd   %xmm6, %xmm3                /* 0.75 - z              */
        divsd   .LC05(%rip), %xmm3          /* / 0.50                */
        movsd   .LC10(%rip), %xmm4
        minsd   %xmm4, %xmm3                /* fz = min(fz,1)        */
        xorpd   %xmm4, %xmm4
        maxsd   %xmm4, %xmm3                /* fz = max(fz,0)        */
        maxsd   %xmm3, %xmm1                /* f = a > fz ? a : fz   */
        movsd   %xmm1, %xmm0
.Lflatend:
        minsd   .LC10(%rip), %xmm0          /* f = f < 1 ? f : 1     */
        ret

/* ------------------------------------------------------------------ */
/* reconstruct: rdi = i, xmm0 = f, r8 = qm, r9 = qp                   */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lreconstruct:
        movsd   %xmm0, -152(%rbp)           /* f                     */
        movsd   .LC10(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -144(%rbp)           /* 1 - f                 */

        leaq    (,%rdi,8), %rax
        subq    %rdi, %rax
        leaq    (,%rax,8), %rax
        leaq    168(%r12,%rax), %rax        /* &Q(i,0)               */

        xorq    %rcx, %rcx                  /* v = 0                 */
.Lrecv:
        movsd   -112(%rax,%rcx,8), %xmm0    /* s0 = Q(i-2,v)         */
        movsd   -56(%rax,%rcx,8), %xmm1     /* s1 = Q(i-1,v)         */
        movsd   (%rax,%rcx,8), %xmm2        /* s2 = Q(i,v)           */
        movsd   56(%rax,%rcx,8), %xmm3      /* s3 = Q(i+1,v)         */
        movsd   112(%rax,%rcx,8), %xmm4     /* s4 = Q(i+2,v)         */

        /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
        movsd   %xmm0, %xmm5
        addsd   %xmm0, %xmm5                /* 2*s0                  */
        movsd   %xmm1, %xmm6
        mulsd   .LC7(%rip), %xmm6           /* 7*s1                  */
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   .LC11(%rip), %xmm6          /* 11*s2                 */
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -200(%rbp)

        /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
        movsd   %xmm2, %xmm5
        mulsd   .LC5(%rip), %xmm5           /* 5*s2                  */
        subsd   %xmm1, %xmm5
        movsd   %xmm3, %xmm6
        addsd   %xmm3, %xmm6                /* 2*s3                  */
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -192(%rbp)

        /* cp3 = (2*s2 + 5*s3 - s4)/6 */
        movsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5                /* 2*s2                  */
        movsd   %xmm3, %xmm6
        mulsd   .LC5(%rip), %xmm6           /* 5*s3                  */
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -184(%rbp)

        /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
        movsd   %xmm1, %xmm5
        mulsd   .LC5(%rip), %xmm5           /* 5*s1                  */
        subsd   %xmm0, %xmm5
        movsd   %xmm2, %xmm6
        addsd   %xmm2, %xmm6                /* 2*s2                  */
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -176(%rbp)

        /* cm2 = (2*s1 + 5*s2 - s3)/6 */
        movsd   %xmm1, %xmm5
        addsd   %xmm1, %xmm5                /* 2*s1                  */
        movsd   %xmm2, %xmm6
        mulsd   .LC5(%rip), %xmm6           /* 5*s2                  */
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -168(%rbp)

        /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
        movsd   %xmm2, %xmm5
        mulsd   .LC11(%rip), %xmm5          /* 11*s2                 */
        movsd   %xmm3, %xmm6
        mulsd   .LC7(%rip), %xmm6           /* 7*s3                  */
        subsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        addsd   %xmm4, %xmm6                /* 2*s4                  */
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        movsd   %xmm5, -160(%rbp)

        /* ---- b1 ---- */
        movsd   %xmm1, %xmm5
        addsd   %xmm1, %xmm5                /* 2*s1                  */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                /* t = s0-2*s1+s2        */
        mulsd   %xmm6, %xmm6                /* t*t                   */
        mulsd   .LC13d12(%rip), %xmm6       /* 13/12 * (t*t)         */
        movsd   %xmm1, %xmm7
        mulsd   .LC4(%rip), %xmm7           /* 4*s1                  */
        movsd   %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   .LC3(%rip), %xmm9           /* 3*s2                  */
        addsd   %xmm9, %xmm8                /* u = s0-4*s1+3*s2      */
        mulsd   %xmm8, %xmm8                /* u*u                   */
        mulsd   .LC025(%rip), %xmm8
        addsd   %xmm8, %xmm6                /* b1                    */
        movsd   %xmm6, -136(%rbp)

        /* ---- b2 ---- */
        movsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5                /* 2*s2                  */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6                /* t = s1-2*s2+s3        */
        mulsd   %xmm6, %xmm6
        mulsd   .LC13d12(%rip), %xmm6
        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7                /* u = s1 - s3           */
        mulsd   %xmm7, %xmm7
        mulsd   .LC025(%rip), %xmm7
        addsd   %xmm7, %xmm6                /* b2                    */
        movsd   %xmm6, -128(%rbp)

        /* ---- b3 ---- */
        movsd   %xmm3, %xmm5
        addsd   %xmm3, %xmm5                /* 2*s3                  */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6                /* t = s2-2*s3+s4        */
        mulsd   %xmm6, %xmm6
        mulsd   .LC13d12(%rip), %xmm6
        movsd   %xmm2, %xmm7
        mulsd   .LC3(%rip), %xmm7           /* 3*s2                  */
        movsd   %xmm3, %xmm8
        mulsd   .LC4(%rip), %xmm8           /* 4*s3                  */
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7                /* u = 3*s2-4*s3+s4      */
        mulsd   %xmm7, %xmm7
        mulsd   .LC025(%rip), %xmm7
        addsd   %xmm7, %xmm6                /* b3                    */
        movsd   %xmm6, -120(%rbp)

        /* ---- tau = |b1 - b3|, then smooth the betas ---- */
        movsd   -136(%rbp), %xmm0
        subsd   %xmm6, %xmm0                /* b1 - b3               */
        andpd   .LCabs(%rip), %xmm0
        movsd   %xmm0, -112(%rbp)           /* tau                   */

        movsd   -136(%rbp), %xmm1
        addsd   .LC1em36(%rip), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC10(%rip), %xmm2
        movsd   %xmm2, -136(%rbp)           /* b1'                   */

        movsd   -128(%rbp), %xmm1
        addsd   .LC1em36(%rip), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC10(%rip), %xmm2
        movsd   %xmm2, -128(%rbp)           /* b2'                   */

        movsd   -120(%rbp), %xmm1
        addsd   .LC1em36(%rip), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        addsd   .LC10(%rip), %xmm2
        movsd   %xmm2, -120(%rbp)           /* b3'                   */

        /* ---- up ---- */
        movsd   -136(%rbp), %xmm1
        mulsd   .LC001(%rip), %xmm1         /* w1 = 0.1*b1           */
        movsd   -128(%rbp), %xmm2
        mulsd   .LC06(%rip), %xmm2          /* w2 = 0.6*b2           */
        movsd   -120(%rbp), %xmm3
        mulsd   .LC03(%rip), %xmm3          /* w3 = 0.3*b3           */
        movsd   %xmm1, %xmm4
        addsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm4                /* sum                   */
        divsd   %xmm4, %xmm1
        divsd   %xmm4, %xmm2
        divsd   %xmm4, %xmm3
        mulsd   -200(%rbp), %xmm1           /* * cp1                 */
        mulsd   -192(%rbp), %xmm2           /* * cp2                 */
        mulsd   -184(%rbp), %xmm3           /* * cp3                 */
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1                /* up                    */
        movsd   %xmm1, -80(%rbp)

        /* ---- um ---- */
        movsd   -136(%rbp), %xmm5
        mulsd   .LC03(%rip), %xmm5          /* w1 = 0.3*b1           */
        movsd   -128(%rbp), %xmm6
        mulsd   .LC06(%rip), %xmm6          /* w2 = 0.6*b2           */
        movsd   -120(%rbp), %xmm7
        mulsd   .LC001(%rip), %xmm7         /* w3 = 0.1*b3           */
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8                /* sum                   */
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        mulsd   -176(%rbp), %xmm5           /* * cm1                 */
        mulsd   -168(%rbp), %xmm6           /* * cm2                 */
        mulsd   -160(%rbp), %xmm7           /* * cm3                 */
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5                /* um                    */

        /* ---- blend with f and central value ---- */
        movsd   (%rax,%rcx,8), %xmm2        /* s2                    */
        movsd   -152(%rbp), %xmm3           /* f                     */
        movsd   -144(%rbp), %xmm4           /* 1 - f                 */

        movsd   %xmm5, %xmm6                /* um                    */
        mulsd   %xmm3, %xmm6                /* f*um                  */
        movsd   %xmm4, %xmm7
        mulsd   %xmm2, %xmm7                /* (1-f)*s2              */
        addsd   %xmm7, %xmm6                /* um                    */

        movsd   -80(%rbp), %xmm1            /* up                    */
        mulsd   %xmm3, %xmm1                /* f*up                  */
        movsd   %xmm4, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm1                /* up                    */

        /* if ((up - s2) * (s2 - um) <= 0) { um = s2; up = s2; } */
        movsd   %xmm1, %xmm8
        subsd   %xmm2, %xmm8                /* up - s2               */
        movsd   %xmm2, %xmm9
        subsd   %xmm6, %xmm9                /* s2 - um               */
        mulsd   %xmm9, %xmm8
        xorpd   %xmm9, %xmm9
        ucomisd %xmm9, %xmm8
        jp      .Lrecnclip
        ja      .Lrecnclip
        movsd   %xmm2, %xmm6
        movsd   %xmm2, %xmm1
.Lrecnclip:
        movsd   %xmm6, (%r8,%rcx,8)         /* qm[v]                 */
        movsd   %xmm1, (%r9,%rcx,8)         /* qp[v]                 */

        incq    %rcx
        cmpq    $7, %rcx
        jl      .Lrecv

        /* floors */
        movsd   (%r8), %xmm0
        maxsd   -232(%rbp), %xmm0
        movsd   %xmm0, (%r8)
        movsd   32(%r8), %xmm0
        maxsd   -224(%rbp), %xmm0
        movsd   %xmm0, 32(%r8)
        movsd   (%r9), %xmm0
        maxsd   -232(%rbp), %xmm0
        movsd   %xmm0, (%r9)
        movsd   32(%r9), %xmm0
        maxsd   -224(%rbp), %xmm0
        movsd   %xmm0, 32(%r9)
        ret

/* ------------------------------------------------------------------ */
/* cons: rdi = q, rsi = u                                             */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lcons:
        movsd   0(%rdi), %xmm0              /* d                     */
        movsd   %xmm0, 0(%rsi)              /* u[0]                  */
        movsd   %xmm0, %xmm6
        mulsd   .LC05(%rip), %xmm6          /* 0.5*d                 */
        movsd   8(%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 8(%rsi)              /* u[1]                  */
        movsd   16(%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 16(%rsi)             /* u[2]                  */
        movsd   24(%rdi), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 24(%rsi)             /* u[3]                  */

        movsd   8(%rdi), %xmm4
        mulsd   %xmm4, %xmm4                /* vx*vx                 */
        movsd   16(%rdi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%rdi), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4                /* vx^2+vy^2+vz^2        */
        mulsd   %xmm4, %xmm6                /* 0.5*d*(...)           */
        addsd   48(%rdi), %xmm6             /* + rho_e               */
        movsd   %xmm6, 32(%rsi)             /* u[4]                  */
        ret

/* ------------------------------------------------------------------ */
/* phys: rdi = q, rsi = u, rdx = f                                    */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lphys:
        movsd   8(%rdi), %xmm7              /* un = q[VELX]          */
        movsd   0(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 0(%rdx)              /* f[0]                  */
        movsd   8(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   32(%rdi), %xmm0             /* + q[PRES]             */
        movsd   %xmm0, 8(%rdx)              /* f[1]                  */
        movsd   16(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 16(%rdx)             /* f[2]                  */
        movsd   24(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 24(%rdx)             /* f[3]                  */
        movsd   32(%rsi), %xmm0             /* u[4]                  */
        addsd   32(%rdi), %xmm0             /* + q[PRES]             */
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 32(%rdx)             /* f[4]                  */
        ret

/* ------------------------------------------------------------------ */
/* star: rdi = q, rsi = u, rdx = us,                                  */
/*       xmm0 = bound, xmm1 = contact, xmm2 = pstar                  */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lstar:
        movsd   8(%rdi), %xmm3              /* un = q[VELX]          */
        movsd   %xmm0, %xmm4
        subsd   %xmm3, %xmm4                /* numer = bound - un    */
        movsd   %xmm0, %xmm5
        subsd   %xmm1, %xmm5                /* denom = bound-contact */

        movsd   0(%rdi), %xmm6              /* d                     */
        mulsd   %xmm4, %xmm6                /* d*numer               */
        divsd   %xmm5, %xmm6                /* /denom                */
        movsd   %xmm6, 0(%rdx)              /* us[0]                 */

        movsd   16(%rsi), %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm5, %xmm7
        movsd   %xmm7, 16(%rdx)             /* us[2]                 */

        movsd   24(%rsi), %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm5, %xmm7
        movsd   %xmm7, 24(%rdx)             /* us[3]                 */

        movsd   %xmm6, %xmm7
        mulsd   %xmm1, %xmm7                /* us[0]*contact         */
        movsd   %xmm7, 8(%rdx)              /* us[1]                 */

        movsd   32(%rsi), %xmm7             /* u[4]                  */
        mulsd   %xmm4, %xmm7                /* u[4]*numer            */
        mulsd   %xmm1, %xmm2                /* pstar*contact         */
        addsd   %xmm2, %xmm7
        movsd   32(%rdi), %xmm2             /* q[PRES]               */
        mulsd   %xmm3, %xmm2                /* q[PRES]*un            */
        subsd   %xmm2, %xmm7
        divsd   %xmm5, %xmm7
        movsd   %xmm7, 32(%rdx)             /* us[4]                 */
        ret

/* ------------------------------------------------------------------ */
/* riemann: rdi = L, rsi = R, edx = hll, rcx = F                      */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lriemann:
        movq    %rdi, %r8                   /* L                     */
        movq    %rsi, %r9                   /* R                     */
        movq    %rcx, %r11                  /* F                     */
        movl    %edx, %r10d                 /* hll                   */

        /* m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
        movsd   0(%r8), %xmm0
        minsd   0(%r9), %xmm0
        minsd   32(%r8), %xmm0
        minsd   32(%r9), %xmm0
        movsd   -240(%rbp), %xmm1           /* tiny                  */
        ucomisd %xmm0, %xmm1                /* dst = tiny, src = m   */
        ja      .Lr_zero                    /* tiny > m  <=>  m<tiny */

        /* al = sqrt(L[GAMC]*L[PRES]/L[DENS]) */
        movsd   40(%r8), %xmm0
        mulsd   32(%r8), %xmm0
        divsd   0(%r8), %xmm0
        sqrtsd  %xmm0, %xmm0

        /* ar = sqrt(R[GAMC]*R[PRES]/R[DENS]) */
        movsd   40(%r9), %xmm1
        mulsd   32(%r9), %xmm1
        divsd   0(%r9), %xmm1
        sqrtsd  %xmm1, %xmm1

        /* sl = min(L[VELX]-al, R[VELX]-ar) */
        movsd   8(%r8), %xmm2
        subsd   %xmm0, %xmm2
        movsd   8(%r9), %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm2
        movsd   %xmm2, -104(%rbp)           /* sl                    */

        /* sr = max(L[VELX]+al, R[VELX]+ar) */
        movsd   8(%r8), %xmm4
        addsd   %xmm0, %xmm4
        movsd   8(%r9), %xmm5
        addsd   %xmm1, %xmm5
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, -96(%rbp)            /* sr                    */

        /* conserved states and physical fluxes */
        movq    %r8, %rdi
        leaq    -520(%rbp), %rsi            /* ul                    */
        call    .Lcons
        movq    %r9, %rdi
        leaq    -480(%rbp), %rsi            /* ur                    */
        call    .Lcons
        movq    %r8, %rdi
        leaq    -520(%rbp), %rsi
        leaq    -440(%rbp), %rdx            /* fl                    */
        call    .Lphys
        movq    %r9, %rdi
        leaq    -480(%rbp), %rsi
        leaq    -400(%rbp), %rdx            /* fr                    */
        call    .Lphys

        testl   %r10d, %r10d
        jnz     .Lr_hll

        /* ---- non-HLL: exact/two-state Riemann ---- */
        movsd   -104(%rbp), %xmm0           /* sl                    */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0                /* dst = sl, src = 0     */
        jae     .Lr_copyfl                  /* sl >= 0               */
        movsd   -96(%rbp), %xmm2            /* sr                    */
        ucomisd %xmm2, %xmm1                /* dst = 0, src = sr     */
        ja      .Lr_copyfr                  /* 0 > sr              */
        jmp     .Lr_contact

        /* ---- HLL ---- */
.Lr_hll:
        movsd   -104(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lr_copyfl                  /* sl > 0                */
        movsd   -96(%rbp), %xmm2
        ucomisd %xmm2, %xmm1
        ja      .Lr_copyfr                  /* sr < 0                */

        movsd   -104(%rbp), %xmm0           /* sl                    */
        movsd   -96(%rbp), %xmm1            /* sr                    */
        movsd   %xmm1, %xmm2
        subsd   %xmm0, %xmm2                /* sr - sl               */
        movsd   %xmm1, %xmm3
        mulsd   %xmm0, %xmm3                /* sr*sl                 */
        xorq    %rcx, %rcx
.Lr_hllloop:
        movsd   -440(%rbp,%rcx,8), %xmm4    /* fl                    */
        mulsd   %xmm1, %xmm4                /* sr*fl                 */
        movsd   -400(%rbp,%rcx,8), %xmm5    /* fr                    */
        mulsd   %xmm0, %xmm5                /* sl*fr                 */
        subsd   %xmm5, %xmm4
        movsd   -480(%rbp,%rcx,8), %xmm5    /* ur                    */
        subsd   -520(%rbp,%rcx,8), %xmm5    /* ur - ul               */
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lr_hllloop
        ret

.Lr_copyfl:
        xorq    %rcx, %rcx
.Lr_copyfl_loop:
        movsd   -440(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lr_copyfl_loop
        ret

.Lr_copyfr:
        xorq    %rcx, %rcx
.Lr_copyfr_loop:
        movsd   -400(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lr_copyfr_loop
        ret

        /* ---- two-rarefaction/contact star state ---- */
.Lr_contact:
        movsd   -104(%rbp), %xmm0           /* sl                    */
        subsd   8(%r8), %xmm0               /* sl - L[VELX]          */
        mulsd   0(%r8), %xmm0               /* lm                    */

        movsd   -96(%rbp), %xmm1            /* sr                    */
        subsd   8(%r9), %xmm1               /* sr - R[VELX]          */
        mulsd   0(%r9), %xmm1               /* rm                    */

        movsd   %xmm1, %xmm2
        mulsd   8(%r9), %xmm2               /* rm*R[VELX]            */
        movsd   %xmm0, %xmm3
        mulsd   8(%r8), %xmm3               /* lm*L[VELX]            */
        subsd   %xmm3, %xmm2
        addsd   32(%r8), %xmm2              /* + L[PRES]             */
        subsd   32(%r9), %xmm2              /* - R[PRES]             */
        movsd   %xmm1, %xmm3
        subsd   %xmm0, %xmm3                /* rm - lm               */
        divsd   %xmm3, %xmm2                /* contact               */

        movsd   %xmm2, %xmm4
        subsd   8(%r8), %xmm4               /* contact - L[VELX]     */
        mulsd   %xmm0, %xmm4
        addsd   32(%r8), %xmm4              /* pstar                 */

        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm2                /* dst = contact, src = 0 */
        jae     .Lr_starL

        /* star on the right */
        movq    %r9, %rdi
        leaq    -480(%rbp), %rsi
        leaq    -360(%rbp), %rdx            /* us                    */
        movsd   -96(%rbp), %xmm0            /* bound = sr            */
        movapd  %xmm2, %xmm1                /* contact               */
        movapd  %xmm4, %xmm2                /* pstar                 */
        call    .Lstar

        movsd   -96(%rbp), %xmm7            /* sr                    */
        xorq    %rcx, %rcx
.Lr_frloop:
        movsd   -360(%rbp,%rcx,8), %xmm0    /* us                    */
        subsd   -480(%rbp,%rcx,8), %xmm0    /* - ur                  */
        mulsd   %xmm7, %xmm0
        addsd   -400(%rbp,%rcx,8), %xmm0    /* + fr                  */
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lr_frloop
        ret

.Lr_starL:
        movq    %r8, %rdi
        leaq    -520(%rbp), %rsi
        leaq    -360(%rbp), %rdx            /* us                    */
        movsd   -104(%rbp), %xmm0           /* bound = sl            */
        movapd  %xmm2, %xmm1
        movapd  %xmm4, %xmm2
        call    .Lstar

        movsd   -104(%rbp), %xmm7           /* sl                    */
        xorq    %rcx, %rcx
.Lr_flloop:
        movsd   -360(%rbp,%rcx,8), %xmm0    /* us                    */
        subsd   -520(%rbp,%rcx,8), %xmm0    /* - ul                  */
        mulsd   %xmm7, %xmm0
        addsd   -440(%rbp,%rcx,8), %xmm0    /* + fl                  */
        movsd   %xmm0, (%r11,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lr_flloop
        ret

.Lr_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   %xmm0, 8(%r11)
        movsd   %xmm0, 16(%r11)
        movsd   %xmm0, 24(%r11)
        movsd   %xmm0, 32(%r11)
        ret

/* ------------------------------------------------------------------ */
        .section .rodata
        .align 8
.LCzero:        .double 0.0
.LC001:         .double 0.1
.LC025:         .double 0.25
.LC03:          .double 0.3
.LC05:          .double 0.5
.LC06:          .double 0.6
.LC075:         .double 0.75
.LC085:         .double 0.85
.LC10:          .double 1.0
.LC1em36:       .double 1e-36
.LC1em99:       .double 1e-99
.LC2:           .double 2.0
.LC3:           .double 3.0
.LC4:           .double 4.0
.LC5:           .double 5.0
.LC6:           .double 6.0
.LC7:           .double 7.0
.LC11:          .double 11.0
        .align 8
.LC13d12:       .quad   0x3FF1555555555555      /* 13.0/12          */
        .align 16
.LCabs:         .quad   0x7FFFFFFFFFFFFFFF
                .quad   0x7FFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
