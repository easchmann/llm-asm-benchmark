/*
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux);
 *
 *  x86-64 / System V ABI, SSE2 (also fine for AVX-capable CPUs), no external calls.
 *
 *  Stack frame layout (offsets from %rsp):
 *     0x00 - 0x37 : buffer holding right[c-1] (7 doubles)
 *     0x40 - 0x77 : buffer holding right[c]   (7 doubles)
 *     0x80 - 0xB7 : left[c]                   (7 doubles)
 *     0xC0        : tiny
 *     0xC8        : smalldens
 *     0xD0        : smallpres
 *     0xD8        : cvisc
 *     0xE0        : flat[c]
 *     0xE8 /0xF0  : SL / SR
 *     0xF8        : lm  (later: nu)
 *     0x100       : S
 *     0x108       : u_K
 *     0x110       : p_K
 *     0x118       : qs
 *     0x120       : U_L[5]
 *     0x148       : F_L[5]
 *     0x170       : U_R[5]
 *     0x198       : F_R[5]
 *     0x1C0       : U_star[5]
 *     0x1E8       : F[5]
 *     0x210       : ps
 */

        .section .rodata
        .p2align 4
.LCabs: .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCzero:.double 0.0
.LCone: .double 1.0
.LCfive:.double 5.0
.LCsix: .double 6.0
.LCsev: .double 7.0
.LCele: .double 11.0
.LChalf:.double 0.5
.LCqtr: .double 0.25
.LC085: .double 0.85
.LC010: .double 0.10
.LC075: .double 0.75
.LC050: .double 0.50
.LCw01: .double 0.1
.LCw03: .double 0.3
.LCw06: .double 0.6
.LC1312:.quad   0x3FF1555555555555          /* 13.0/12.0 */
.LC1em36:.double 1e-36
.LC1em99:.double 1e-99

        .text
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux,@function
ni_faceflux:
        pushq   %rbp
        movq    %rsp,%rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $536,%rsp

        movq    %rdi,%rbx                   /* n            */
        movq    %rsi,%r12                   /* q            */
        movq    %rdx,%r13                   /* shock        */
        movq    %rcx,%r14                   /* hybrid       */
        movq    %r8,%r15                    /* flux         */
        movsd   %xmm0,0xC0(%rsp)            /* tiny         */
        movsd   %xmm1,0xC8(%rsp)            /* smalldens    */
        movsd   %xmm2,0xD0(%rsp)            /* smallpres    */
        movsd   %xmm3,0xD8(%rsp)            /* cvisc        */

        leaq    112(%r12),%rsi              /* &cell c = -1 */
        movq    %rsp,%r8                    /* right[c-1]   */
        leaq    64(%rsp),%r9                /* right[c]     */
        leaq    -40(%r15),%r10              /* &flux[5*f]   */
        leaq    -8(%r13),%r11               /* &shock[c]    */
        movq    $-1,%rdi                    /* c = -1       */

        .p2align 4
.Lcell:
        /* ---------- 1. flattening coefficient ---------- */
        movsd   88(%rsi),%xmm0              /* p[c+1]       */
        subsd   -24(%rsi),%xmm0             /* - p[c-1]     */
        andpd   .LCabs(%rip),%xmm0          /* d1           */
        movsd   144(%rsi),%xmm1             /* p[c+2]       */
        subsd   -80(%rsi),%xmm1
        andpd   .LCabs(%rip),%xmm1          /* d2           */
        movsd   .LC1em99(%rip),%xmm2
        maxsd   %xmm1,%xmm2                 /* max(d2,1e-99)*/
        movapd  %xmm0,%xmm3
        divsd   %xmm2,%xmm3                 /* b            */
        movsd   24(%rsi),%xmm4              /* gamma[c]     */
        mulsd   32(%rsi),%xmm4              /* * p[c]       */
        movapd  %xmm0,%xmm5
        divsd   %xmm4,%xmm5                 /* z            */
        movsd   .LC085(%rip),%xmm6
        subsd   %xmm3,%xmm6
        divsd   .LC010(%rip),%xmm6
        minsd   .LCone(%rip),%xmm6
        maxsd   .LCzero(%rip),%xmm6         /* a            */
        movsd   .LCone(%rip),%xmm7          /* g = 1        */
        movsd   64(%rsi),%xmm8              /* u[c+1]       */
        comisd  8(%rsi),%xmm8               /* vs u[c]      */
        jnb     .Lflat
        movsd   .LC075(%rip),%xmm9
        subsd   %xmm5,%xmm9
        divsd   .LC050(%rip),%xmm9
        minsd   .LCone(%rip),%xmm9
        maxsd   %xmm6,%xmm9
        movapd  %xmm9,%xmm7
.Lflat:
        minsd   .LCone(%rip),%xmm7
        movsd   %xmm7,0xE0(%rsp)            /* flat[c]      */

        /* ---------- 2. face states ---------- */
        movq    %rsi,%rcx                   /* ptr to s2[k] */
        xorl    %edx,%edx                   /* k = 0        */
        .p2align 4
.Lkloop:
        movsd   -112(%rcx),%xmm0            /* s0 */
        movsd   -56(%rcx),%xmm1             /* s1 */
        movsd   0(%rcx),%xmm2               /* s2 */
        movsd   56(%rcx),%xmm3              /* s3 */
        movsd   112(%rcx),%xmm4             /* s4 */

        /* beta1 */
        movapd  %xmm1,%xmm5
        addsd   %xmm5,%xmm5                 /* 2*s1 */
        movapd  %xmm0,%xmm6
        subsd   %xmm5,%xmm6
        addsd   %xmm2,%xmm6                 /* s0-2*s1+s2 */
        mulsd   %xmm6,%xmm6
        movapd  %xmm6,%xmm7
        mulsd   .LC1312(%rip),%xmm7
        movapd  %xmm1,%xmm5
        addsd   %xmm5,%xmm5
        addsd   %xmm5,%xmm5                 /* 4*s1 */
        movapd  %xmm0,%xmm6
        subsd   %xmm5,%xmm6
        movapd  %xmm2,%xmm5
        addsd   %xmm5,%xmm5
        addsd   %xmm2,%xmm5                 /* 3*s2 */
        addsd   %xmm5,%xmm6
        mulsd   %xmm6,%xmm6
        mulsd   .LCqtr(%rip),%xmm6
        addsd   %xmm6,%xmm7
        movapd  %xmm7,%xmm10                /* beta1 */

        /* beta2 */
        movapd  %xmm2,%xmm5
        addsd   %xmm5,%xmm5
        movapd  %xmm1,%xmm6
        subsd   %xmm5,%xmm6
        addsd   %xmm3,%xmm6
        mulsd   %xmm6,%xmm6
        movapd  %xmm6,%xmm7
        mulsd   .LC1312(%rip),%xmm7
        movapd  %xmm1,%xmm6
        subsd   %xmm3,%xmm6
        mulsd   %xmm6,%xmm6
        mulsd   .LCqtr(%rip),%xmm6
        addsd   %xmm6,%xmm7
        movapd  %xmm7,%xmm11                /* beta2 */

        /* beta3 */
        movapd  %xmm3,%xmm5
        addsd   %xmm5,%xmm5
        movapd  %xmm2,%xmm6
        subsd   %xmm5,%xmm6
        addsd   %xmm4,%xmm6
        mulsd   %xmm6,%xmm6
        movapd  %xmm6,%xmm7
        mulsd   .LC1312(%rip),%xmm7
        movapd  %xmm2,%xmm5
        addsd   %xmm5,%xmm5
        addsd   %xmm2,%xmm5                 /* 3*s2 */
        movapd  %xmm3,%xmm6
        addsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm6                 /* 4*s3 */
        subsd   %xmm6,%xmm5
        addsd   %xmm4,%xmm5
        mulsd   %xmm5,%xmm5
        mulsd   .LCqtr(%rip),%xmm5
        addsd   %xmm5,%xmm7
        movapd  %xmm7,%xmm12                /* beta3 */

        /* tau = |beta1-beta3| , ck */
        movapd  %xmm10,%xmm13
        subsd   %xmm12,%xmm13
        andpd   .LCabs(%rip),%xmm13
        movapd  %xmm10,%xmm5
        addsd   .LC1em36(%rip),%xmm5
        movapd  %xmm13,%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LCone(%rip),%xmm6
        movsd   %xmm6,0xE8(%rsp)            /* c1 */
        movapd  %xmm11,%xmm5
        addsd   .LC1em36(%rip),%xmm5
        movapd  %xmm13,%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LCone(%rip),%xmm6
        movsd   %xmm6,0xF0(%rsp)            /* c2 */
        movapd  %xmm12,%xmm5
        addsd   .LC1em36(%rip),%xmm5
        movapd  %xmm13,%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LCone(%rip),%xmm6
        movsd   %xmm6,0xF8(%rsp)            /* c3 */

        /* R1,R2,R3 */
        movapd  %xmm0,%xmm5
        addsd   %xmm5,%xmm5                 /* 2*s0 */
        movapd  %xmm1,%xmm6
        mulsd   .LCsev(%rip),%xmm6
        subsd   %xmm6,%xmm5
        movapd  %xmm2,%xmm6
        mulsd   .LCele(%rip),%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LCsix(%rip),%xmm5
        movapd  %xmm5,%xmm8                 /* R1 */
        movapd  %xmm2,%xmm5
        mulsd   .LCfive(%rip),%xmm5
        subsd   %xmm1,%xmm5
        movapd  %xmm3,%xmm6
        addsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LCsix(%rip),%xmm5
        movapd  %xmm5,%xmm9                 /* R2 */
        movapd  %xmm2,%xmm5
        addsd   %xmm5,%xmm5
        movapd  %xmm3,%xmm6
        mulsd   .LCfive(%rip),%xmm6
        addsd   %xmm6,%xmm5
        subsd   %xmm4,%xmm5
        divsd   .LCsix(%rip),%xmm5          /* R3 */

        /* right weights (0.1,0.6,0.3)*ck */
        movsd   0xE8(%rsp),%xmm6
        mulsd   .LCw01(%rip),%xmm6
        movsd   0xF0(%rsp),%xmm7
        mulsd   .LCw06(%rip),%xmm7
        movsd   0xF8(%rsp),%xmm13
        mulsd   .LCw03(%rip),%xmm13
        movapd  %xmm6,%xmm14
        addsd   %xmm7,%xmm14
        addsd   %xmm13,%xmm14               /* wsum */
        mulsd   %xmm8,%xmm6
        mulsd   %xmm9,%xmm7
        mulsd   %xmm5,%xmm13
        addsd   %xmm7,%xmm6
        addsd   %xmm13,%xmm6
        divsd   %xmm14,%xmm6                /* r */
        movsd   %xmm6,0x100(%rsp)

        /* L1,L2,L3 */
        movapd  %xmm1,%xmm5
        mulsd   .LCfive(%rip),%xmm5
        subsd   %xmm0,%xmm5
        movapd  %xmm2,%xmm6
        addsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LCsix(%rip),%xmm5
        movapd  %xmm5,%xmm8                 /* L1 */
        movapd  %xmm1,%xmm5
        addsd   %xmm5,%xmm5
        movapd  %xmm2,%xmm6
        mulsd   .LCfive(%rip),%xmm6
        addsd   %xmm6,%xmm5
        subsd   %xmm3,%xmm5
        divsd   .LCsix(%rip),%xmm5
        movapd  %xmm5,%xmm9                 /* L2 */
        movapd  %xmm2,%xmm5
        mulsd   .LCele(%rip),%xmm5
        movapd  %xmm3,%xmm6
        mulsd   .LCsev(%rip),%xmm6
        subsd   %xmm6,%xmm5
        movapd  %xmm4,%xmm6
        addsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LCsix(%rip),%xmm5          /* L3 */

        /* left weights (0.3,0.6,0.1)*ck */
        movsd   0xE8(%rsp),%xmm6
        mulsd   .LCw03(%rip),%xmm6
        movsd   0xF0(%rsp),%xmm7
        mulsd   .LCw06(%rip),%xmm7
        movsd   0xF8(%rsp),%xmm13
        mulsd   .LCw01(%rip),%xmm13
        movapd  %xmm6,%xmm14
        addsd   %xmm7,%xmm14
        addsd   %xmm13,%xmm14
        mulsd   %xmm8,%xmm6
        mulsd   %xmm9,%xmm7
        mulsd   %xmm5,%xmm13
        addsd   %xmm7,%xmm6
        addsd   %xmm13,%xmm6
        divsd   %xmm14,%xmm6                /* l */

        /* flattening blend */
        movsd   0xE0(%rsp),%xmm7            /* flat */
        movsd   .LCone(%rip),%xmm8
        subsd   %xmm7,%xmm8                 /* 1-flat */
        mulsd   %xmm2,%xmm8                 /* (1-flat)*s2 */
        mulsd   %xmm7,%xmm6
        addsd   %xmm8,%xmm6                 /* l */
        movsd   0x100(%rsp),%xmm9
        mulsd   %xmm7,%xmm9
        addsd   %xmm8,%xmm9                 /* r */

        /* thin cell correction */
        movapd  %xmm9,%xmm7
        subsd   %xmm2,%xmm7                 /* r - s2 */
        movapd  %xmm2,%xmm8
        subsd   %xmm6,%xmm8                 /* s2 - l */
        mulsd   %xmm8,%xmm7
        ucomisd .LCzero(%rip),%xmm7
        ja      .Lnoct
        movapd  %xmm2,%xmm6
        movapd  %xmm2,%xmm9
.Lnoct:
        movsd   %xmm6,0x80(%rsp,%rdx,8)     /* left[c][k]  */
        movsd   %xmm9,(%r9,%rdx,8)          /* right[c][k] */

        addq    $8,%rcx
        incl    %edx
        cmpl    $7,%edx
        jl      .Lkloop

        /* rho, p floors */
        movsd   0x80(%rsp),%xmm0
        maxsd   0xC8(%rsp),%xmm0
        movsd   %xmm0,0x80(%rsp)
        movsd   0xA0(%rsp),%xmm0
        maxsd   0xD0(%rsp),%xmm0
        movsd   %xmm0,0xA0(%rsp)
        movsd   0(%r9),%xmm0
        maxsd   0xC8(%rsp),%xmm0
        movsd   %xmm0,0(%r9)
        movsd   32(%r9),%xmm0
        maxsd   0xD0(%rsp),%xmm0
        movsd   %xmm0,32(%r9)

        /* ---------- 3. Riemann flux at face f = c ---------- */
        testq   %rdi,%rdi
        js      .Ladvance

        /* tiny check */
        movsd   0(%r8),%xmm0                /* rho_L */
        movsd   0x80(%rsp),%xmm1            /* rho_R */
        minsd   %xmm1,%xmm0
        movsd   32(%r8),%xmm2               /* p_L */
        movsd   0xA0(%rsp),%xmm3            /* p_R */
        minsd   %xmm3,%xmm2
        minsd   %xmm2,%xmm0
        ucomisd 0xC0(%rsp),%xmm0            /* vs tiny */
        jb      .Lzero_flux

        /* sound speeds, wave speeds */
        movsd   40(%r8),%xmm0
        mulsd   32(%r8),%xmm0
        divsd   0(%r8),%xmm0
        sqrtsd  %xmm0,%xmm0                 /* c_L */
        movsd   0xA8(%rsp),%xmm1
        mulsd   0xA0(%rsp),%xmm1
        divsd   0x80(%rsp),%xmm1
        sqrtsd  %xmm1,%xmm1                 /* c_R */
        movsd   8(%r8),%xmm2
        movsd   0x88(%rsp),%xmm3
        movapd  %xmm2,%xmm4
        subsd   %xmm0,%xmm4
        movapd  %xmm3,%xmm5
        subsd   %xmm1,%xmm5
        minsd   %xmm5,%xmm4
        movsd   %xmm4,0xE8(%rsp)            /* SL */
        movapd  %xmm2,%xmm6
        addsd   %xmm0,%xmm6
        movapd  %xmm3,%xmm7
        addsd   %xmm1,%xmm7
        maxsd   %xmm7,%xmm6
        movsd   %xmm6,0xF0(%rsp)            /* SR */

        /* U_L, F_L  (state at %r8) */
        movsd   0(%r8),%xmm0
        movsd   %xmm0,0x120(%rsp)
        movsd   8(%r8),%xmm1
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x128(%rsp)
        movsd   0(%r8),%xmm0
        mulsd   16(%r8),%xmm0
        movsd   %xmm0,0x130(%rsp)
        movsd   0(%r8),%xmm0
        mulsd   24(%r8),%xmm0
        movsd   %xmm0,0x138(%rsp)
        movsd   8(%r8),%xmm2
        mulsd   %xmm2,%xmm2
        movsd   16(%r8),%xmm3
        mulsd   %xmm3,%xmm3
        addsd   %xmm3,%xmm2
        movsd   24(%r8),%xmm3
        mulsd   %xmm3,%xmm3
        addsd   %xmm3,%xmm2
        movsd   0(%r8),%xmm0
        mulsd   %xmm2,%xmm0
        mulsd   .LChalf(%rip),%xmm0
        addsd   48(%r8),%xmm0
        movsd   %xmm0,0x140(%rsp)
        movsd   8(%r8),%xmm1
        movsd   0x120(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x148(%rsp)
        movsd   0x128(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        addsd   32(%r8),%xmm0
        movsd   %xmm0,0x150(%rsp)
        movsd   0x130(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x158(%rsp)
        movsd   0x138(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x160(%rsp)
        movsd   0x140(%rsp),%xmm0
        addsd   32(%r8),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x168(%rsp)

        /* U_R, F_R  (state at 0x80(%rsp)) */
        movsd   0x80(%rsp),%xmm0
        movsd   %xmm0,0x170(%rsp)
        movsd   0x88(%rsp),%xmm1
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x178(%rsp)
        movsd   0x80(%rsp),%xmm0
        mulsd   0x90(%rsp),%xmm0
        movsd   %xmm0,0x180(%rsp)
        movsd   0x80(%rsp),%xmm0
        mulsd   0x98(%rsp),%xmm0
        movsd   %xmm0,0x188(%rsp)
        movsd   0x88(%rsp),%xmm2
        mulsd   %xmm2,%xmm2
        movsd   0x90(%rsp),%xmm3
        mulsd   %xmm3,%xmm3
        addsd   %xmm3,%xmm2
        movsd   0x98(%rsp),%xmm3
        mulsd   %xmm3,%xmm3
        addsd   %xmm3,%xmm2
        movsd   0x80(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        mulsd   .LChalf(%rip),%xmm0
        addsd   0xB0(%rsp),%xmm0
        movsd   %xmm0,0x190(%rsp)
        movsd   0x88(%rsp),%xmm1
        movsd   0x170(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x198(%rsp)
        movsd   0x178(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        addsd   0xA0(%rsp),%xmm0
        movsd   %xmm0,0x1A0(%rsp)
        movsd   0x180(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x1A8(%rsp)
        movsd   0x188(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x1B0(%rsp)
        movsd   0x190(%rsp),%xmm0
        addsd   0xA0(%rsp),%xmm0
        mulsd   %xmm1,%xmm0
        movsd   %xmm0,0x1B8(%rsp)

        /* hybrid / shock test */
        xorl    %eax,%eax
        testq   %r14,%r14
        jz      .Lhlle_done
        movq    (%r11),%rcx
        orq     8(%r11),%rcx
        testq   %rcx,%rcx
        jz      .Lhlle_done
        movl    $1,%eax
.Lhlle_done:
        testl   %eax,%eax
        jnz     .Lhlle

        /* exact Riemann solve */
        movsd   0xE8(%rsp),%xmm0
        movsd   .LCzero(%rip),%xmm1
        ucomisd %xmm1,%xmm0
        jae     .Luse_F_L
        movsd   0xF0(%rsp),%xmm0
        ucomisd %xmm1,%xmm0
        jb      .Luse_F_R

        /* two-wave (phantom) solution */
        movsd   0xE8(%rsp),%xmm0
        subsd   8(%r8),%xmm0
        mulsd   0(%r8),%xmm0
        movsd   %xmm0,0xF8(%rsp)            /* lm */
        movsd   0xF0(%rsp),%xmm1
        subsd   0x88(%rsp),%xmm1
        mulsd   0x80(%rsp),%xmm1            /* rm */
        movapd  %xmm1,%xmm2
        mulsd   0x88(%rsp),%xmm2
        movsd   0xF8(%rsp),%xmm0
        movapd  %xmm0,%xmm3
        mulsd   8(%r8),%xmm3
        subsd   %xmm3,%xmm2
        addsd   32(%r8),%xmm2
        subsd   0xA0(%rsp),%xmm2
        movapd  %xmm1,%xmm4
        subsd   %xmm0,%xmm4
        divsd   %xmm4,%xmm2                 /* qs */
        movsd   %xmm2,0x118(%rsp)
        movapd  %xmm2,%xmm3
        subsd   8(%r8),%xmm3
        mulsd   %xmm0,%xmm3
        addsd   32(%r8),%xmm3
        movsd   %xmm3,0x210(%rsp)           /* ps */

        ucomisd .LCzero(%rip),%xmm2
        jae     .LkL
        leaq    0x170(%rsp),%rax            /* U_R */
        leaq    0x198(%rsp),%rdx            /* F_R */
        movsd   0x88(%rsp),%xmm0
        movsd   %xmm0,0x108(%rsp)           /* u_K */
        movsd   0xA0(%rsp),%xmm0
        movsd   %xmm0,0x110(%rsp)           /* p_K */
        movsd   0xF0(%rsp),%xmm0
        movsd   %xmm0,0x100(%rsp)           /* S = SR */
        jmp     .Lkgot
.LkL:
        leaq    0x120(%rsp),%rax            /* U_L */
        leaq    0x148(%rsp),%rdx            /* F_L */
        movsd   8(%r8),%xmm0
        movsd   %xmm0,0x108(%rsp)           /* u_K */
        movsd   32(%r8),%xmm0
        movsd   %xmm0,0x110(%rsp)           /* p_K */
        movsd   0xE8(%rsp),%xmm0
        movsd   %xmm0,0x100(%rsp)           /* S = SL */
.Lkgot:
        movsd   0x100(%rsp),%xmm0
        subsd   0x108(%rsp),%xmm0           /* nk */
        movsd   0x100(%rsp),%xmm1
        subsd   0x118(%rsp),%xmm1           /* dk */
        movapd  %xmm0,%xmm2
        divsd   %xmm1,%xmm2                 /* nk/dk */
        movsd   (%rax),%xmm3
        mulsd   %xmm2,%xmm3
        movsd   %xmm3,0x1C0(%rsp)           /* U*[0] */
        movapd  %xmm3,%xmm4
        mulsd   0x118(%rsp),%xmm4
        movsd   %xmm4,0x1C8(%rsp)           /* U*[1] */
        movsd   16(%rax),%xmm5
        mulsd   %xmm2,%xmm5
        movsd   %xmm5,0x1D0(%rsp)
        movsd   24(%rax),%xmm5
        mulsd   %xmm2,%xmm5
        movsd   %xmm5,0x1D8(%rsp)
        movsd   32(%rax),%xmm5
        mulsd   %xmm0,%xmm5
        movsd   0x210(%rsp),%xmm6
        mulsd   0x118(%rsp),%xmm6
        addsd   %xmm6,%xmm5
        movsd   0x110(%rsp),%xmm6
        mulsd   0x108(%rsp),%xmm6
        subsd   %xmm6,%xmm5
        divsd   %xmm1,%xmm5
        movsd   %xmm5,0x1E0(%rsp)           /* U*[4] */

        movsd   0x100(%rsp),%xmm6           /* S */
        movsd   0x1C0(%rsp),%xmm0
        subsd   (%rax),%xmm0
        mulsd   %xmm6,%xmm0
        addsd   (%rdx),%xmm0
        movsd   %xmm0,0x1E8(%rsp)
        movsd   0x1C8(%rsp),%xmm0
        subsd   8(%rax),%xmm0
        mulsd   %xmm6,%xmm0
        addsd   8(%rdx),%xmm0
        movsd   %xmm0,0x1F0(%rsp)
        movsd   0x1D0(%rsp),%xmm0
        subsd   16(%rax),%xmm0
        mulsd   %xmm6,%xmm0
        addsd   16(%rdx),%xmm0
        movsd   %xmm0,0x1F8(%rsp)
        movsd   0x1D8(%rsp),%xmm0
        subsd   24(%rax),%xmm0
        mulsd   %xmm6,%xmm0
        addsd   24(%rdx),%xmm0
        movsd   %xmm0,0x200(%rsp)
        movsd   0x1E0(%rsp),%xmm0
        subsd   32(%rax),%xmm0
        mulsd   %xmm6,%xmm0
        addsd   32(%rdx),%xmm0
        movsd   %xmm0,0x208(%rsp)
        jmp     .Lvisc

        /* HLLE */
.Lhlle:
        movsd   0xE8(%rsp),%xmm6
        ucomisd .LCzero(%rip),%xmm6
        ja      .Luse_F_L
        movsd   0xF0(%rsp),%xmm7
        ucomisd .LCzero(%rip),%xmm7
        jb      .Luse_F_R
        movapd  %xmm7,%xmm2                 /* SR */
        movapd  %xmm6,%xmm3                 /* SL */
        movapd  %xmm2,%xmm4
        subsd   %xmm3,%xmm4                 /* SR-SL */
        movapd  %xmm2,%xmm5
        mulsd   %xmm3,%xmm5                 /* SR*SL */

        movsd   0x148(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        movsd   0x198(%rsp),%xmm1
        mulsd   %xmm3,%xmm1
        subsd   %xmm1,%xmm0
        movsd   0x170(%rsp),%xmm1
        subsd   0x120(%rsp),%xmm1
        mulsd   %xmm5,%xmm1
        addsd   %xmm1,%xmm0
        divsd   %xmm4,%xmm0
        movsd   %xmm0,0x1E8(%rsp)

        movsd   0x150(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        movsd   0x1A0(%rsp),%xmm1
        mulsd   %xmm3,%xmm1
        subsd   %xmm1,%xmm0
        movsd   0x178(%rsp),%xmm1
        subsd   0x128(%rsp),%xmm1
        mulsd   %xmm5,%xmm1
        addsd   %xmm1,%xmm0
        divsd   %xmm4,%xmm0
        movsd   %xmm0,0x1F0(%rsp)

        movsd   0x158(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        movsd   0x1A8(%rsp),%xmm1
        mulsd   %xmm3,%xmm1
        subsd   %xmm1,%xmm0
        movsd   0x180(%rsp),%xmm1
        subsd   0x130(%rsp),%xmm1
        mulsd   %xmm5,%xmm1
        addsd   %xmm1,%xmm0
        divsd   %xmm4,%xmm0
        movsd   %xmm0,0x1F8(%rsp)

        movsd   0x160(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        movsd   0x1B0(%rsp),%xmm1
        mulsd   %xmm3,%xmm1
        subsd   %xmm1,%xmm0
        movsd   0x188(%rsp),%xmm1
        subsd   0x138(%rsp),%xmm1
        mulsd   %xmm5,%xmm1
        addsd   %xmm1,%xmm0
        divsd   %xmm4,%xmm0
        movsd   %xmm0,0x200(%rsp)

        movsd   0x168(%rsp),%xmm0
        mulsd   %xmm2,%xmm0
        movsd   0x1B8(%rsp),%xmm1
        mulsd   %xmm3,%xmm1
        subsd   %xmm1,%xmm0
        movsd   0x190(%rsp),%xmm1
        subsd   0x140(%rsp),%xmm1
        mulsd   %xmm5,%xmm1
        addsd   %xmm1,%xmm0
        divsd   %xmm4,%xmm0
        movsd   %xmm0,0x208(%rsp)
        jmp     .Lvisc

        /* pick F_L */
.Luse_F_L:
        leaq    0x148(%rsp),%rax
        jmp     .LcopyF
        /* pick F_R */
.Luse_F_R:
        leaq    0x198(%rsp),%rax
.LcopyF:
        movsd   (%rax),%xmm0
        movsd   %xmm0,0x1E8(%rsp)
        movsd   8(%rax),%xmm0
        movsd   %xmm0,0x1F0(%rsp)
        movsd   16(%rax),%xmm0
        movsd   %xmm0,0x1F8(%rsp)
        movsd   24(%rax),%xmm0
        movsd   %xmm0,0x200(%rsp)
        movsd   32(%rax),%xmm0
        movsd   %xmm0,0x208(%rsp)
        jmp     .Lvisc

        /* degenerate state: zero flux */
.Lzero_flux:
        xorpd   %xmm0,%xmm0
        movsd   %xmm0,0x1E8(%rsp)
        movsd   %xmm0,0x1F0(%rsp)
        movsd   %xmm0,0x1F8(%rsp)
        movsd   %xmm0,0x200(%rsp)
        movsd   %xmm0,0x208(%rsp)

        /* ---------- 4. artificial viscosity ---------- */
.Lvisc:
        movsd   0xD8(%rsp),%xmm0
        ucomisd .LCzero(%rip),%xmm0
        jbe     .Lstore
        movsd   -48(%rsi),%xmm0             /* u_A */
        subsd   8(%rsi),%xmm0               /* - u_B */
        maxsd   .LCzero(%rip),%xmm0
        mulsd   0xD8(%rsp),%xmm0            /* nu */
        movsd   %xmm0,0xF8(%rsp)
        movsd   %xmm0,%xmm7

        /* component 0 */
        movsd   -56(%rsi),%xmm0
        subsd   0(%rsi),%xmm0
        mulsd   %xmm7,%xmm0
        addsd   0x1E8(%rsp),%xmm0
        movsd   %xmm0,0x1E8(%rsp)
        /* component 1 */
        movsd   -56(%rsi),%xmm0
        mulsd   -48(%rsi),%xmm0
        movsd   0(%rsi),%xmm1
        mulsd   8(%rsi),%xmm1
        subsd   %xmm1,%xmm0
        mulsd   %xmm7,%xmm0
        addsd   0x1F0(%rsp),%xmm0
        movsd   %xmm0,0x1F0(%rsp)
        /* component 2 */
        movsd   -56(%rsi),%xmm0
        mulsd   -40(%rsi),%xmm0
        movsd   0(%rsi),%xmm1
        mulsd   16(%rsi),%xmm1
        subsd   %xmm1,%xmm0
        mulsd   %xmm7,%xmm0
        addsd   0x1F8(%rsp),%xmm0
        movsd   %xmm0,0x1F8(%rsp)
        /* component 3 */
        movsd   -56(%rsi),%xmm0
        mulsd   -32(%rsi),%xmm0
        movsd   0(%rsi),%xmm1
        mulsd   24(%rsi),%xmm1
        subsd   %xmm1,%xmm0
        mulsd   %xmm7,%xmm0
        addsd   0x200(%rsp),%xmm0
        movsd   %xmm0,0x200(%rsp)
        /* component 4 */
        movsd   -48(%rsi),%xmm0
        mulsd   %xmm0,%xmm0
        movsd   -40(%rsi),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0
        movsd   -32(%rsi),%xmm1
        mulsd   %xmm1,%xmm1
        addsd   %xmm1,%xmm0
        mulsd   -56(%rsi),%xmm0
        mulsd   .LChalf(%rip),%xmm0
        addsd   -8(%rsi),%xmm0              /* E_A */
        movsd   8(%rsi),%xmm1
        mulsd   %xmm1,%xmm1
        movsd   16(%rsi),%xmm2
        mulsd   %xmm2,%xmm2
        addsd   %xmm2,%xmm1
        movsd   24(%rsi),%xmm2
        mulsd   %xmm2,%xmm2
        addsd   %xmm2,%xmm1
        mulsd   0(%rsi),%xmm1
        mulsd   .LChalf(%rip),%xmm1
        addsd   48(%rsi),%xmm1              /* E_B */
        subsd   %xmm1,%xmm0
        mulsd   %xmm7,%xmm0
        addsd   0x208(%rsp),%xmm0
        movsd   %xmm0,0x208(%rsp)

        /* ---------- store the face flux ---------- */
.Lstore:
        movsd   0x1E8(%rsp),%xmm0
        movsd   %xmm0,0(%r10)
        movsd   0x1F0(%rsp),%xmm0
        movsd   %xmm0,8(%r10)
        movsd   0x1F8(%rsp),%xmm0
        movsd   %xmm0,16(%r10)
        movsd   0x200(%rsp),%xmm0
        movsd   %xmm0,24(%r10)
        movsd   0x208(%rsp),%xmm0
        movsd   %xmm0,32(%r10)

.Ladvance:
        xchg    %r8,%r9
        addq    $56,%rsi
        addq    $40,%r10
        addq    $8,%r11
        incq    %rdi
        cmpq    %rbx,%rdi
        jle     .Lcell

        addq    $536,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux,.-ni_faceflux

        .section .note.GNU-stack,"",@progbits
