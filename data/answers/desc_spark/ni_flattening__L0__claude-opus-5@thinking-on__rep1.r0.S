/* ni_flattening: PPM-style flattening coefficient
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 *   Cell layout: 7 doubles per cell, cells -2 .. n+1,
 *   Q(i,v) = q[7*(i+2)+v]  ->  byte offset 56*(i+2) + 8*v
 *
 *   Main loop processes 4 cells at a time with AVX/AVX2, remainder scalar.
 *   All min/max/compare operations use SSE semantics (second source returned
 *   on "false"/NaN), which matches the C ternaries exactly.
 */

    .text
    .globl ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    112(%rsi), %rax             /* rax -> &Q(0,DENS) */
    xorl    %ecx, %ecx                  /* i = 0 */

    /* constants */
    vbroadcastsd .LC_one(%rip),  %ymm8  /* 1.0    */
    vxorpd  %ymm9, %ymm9, %ymm9         /* 0.0    */
    vbroadcastsd .LC_tiny(%rip), %ymm10 /* 1e-99  */
    vbroadcastsd .LC_085(%rip),  %ymm11 /* 0.85   */
    vbroadcastsd .LC_010(%rip),  %ymm12 /* 0.10   */
    vbroadcastsd .LC_075(%rip),  %ymm13 /* 0.75   */
    vbroadcastsd .LC_two(%rip),  %ymm14 /* 2.0 == 1/0.50 (exact) */
    vbroadcastsd .LC_abs(%rip),  %ymm15 /* 0x7fffffffffffffff */

    movq    %rdi, %r8
    subq    $3, %r8                     /* vector while i < n-3 */
    jle     .Ltail_chk

/* ------------------------------------------------------------------ */
/*  vector loop: cells i .. i+3                                        */
/* ------------------------------------------------------------------ */
    .p2align 4
.Lvloop:
    /* ---- pressures: build [P(i-2),P(i-1),P(i),P(i+1)] and
                             [P(i+2),P(i+3),P(i+4),P(i+5)]           ---- */
    vmovsd  -80(%rax), %xmm0
    vmovhpd -24(%rax), %xmm0, %xmm0
    vmovsd   32(%rax), %xmm1
    vmovhpd  88(%rax), %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0         /* Y0 = P(i-2..i+1) = D */

    vmovsd  144(%rax), %xmm1
    vmovhpd 200(%rax), %xmm1, %xmm1
    vmovsd  256(%rax), %xmm2
    vmovhpd 312(%rax), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1         /* Y1 = P(i+2..i+5) = C */

    vperm2f128 $0x21, %ymm1, %ymm0, %ymm2       /* E = P(i  ..i+3) */
    vshufpd $5, %ymm2, %ymm0, %ymm3             /* B = P(i-1..i+2) */
    vshufpd $5, %ymm1, %ymm2, %ymm4             /* A = P(i+1..i+4) */

    vsubpd  %ymm3, %ymm4, %ymm5                 /* A - B            */
    vandpd  %ymm15, %ymm5, %ymm5                /* dp  = |A-B|      */
    vsubpd  %ymm0, %ymm1, %ymm6                 /* C - D            */
    vandpd  %ymm15, %ymm6, %ymm6                /* dp2 = |C-D|      */
    vmaxpd  %ymm10, %ymm6, %ymm6                /* den = dp2>1e-99?dp2:1e-99 */
    vdivpd  %ymm6, %ymm5, %ymm7                 /* b = dp/den       */

    /* ---- gamc(i..i+3) ---- */
    vmovsd   40(%rax), %xmm0
    vmovhpd  96(%rax), %xmm0, %xmm0
    vmovsd  152(%rax), %xmm1
    vmovhpd 208(%rax), %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0         /* gamc */

    vmulpd  %ymm2, %ymm0, %ymm0                 /* gamc*pres */
    vdivpd  %ymm0, %ymm5, %ymm1                 /* z = dp/(gamc*pres) */

    vsubpd  %ymm7, %ymm11, %ymm7                /* 0.85 - b  */
    vdivpd  %ymm12, %ymm7, %ymm7                /* a = /0.10 */
    vminpd  %ymm8, %ymm7, %ymm7                 /* a<1?a:1   */
    vmaxpd  %ymm9, %ymm7, %ymm7                 /* a>0?a:0   */

    vsubpd  %ymm1, %ymm13, %ymm1                /* 0.75 - z  */
    vmulpd  %ymm14, %ymm1, %ymm1                /* fz = /0.50 */
    vminpd  %ymm8, %ymm1, %ymm1                 /* fz<1?fz:1 */
    vmaxpd  %ymm1, %ymm7, %ymm3                 /* cand = a>fz?a:fz */

    /* ---- x-velocities: V(i..i+3) and V(i+1..i+4) ---- */
    vmovsd    8(%rax), %xmm0
    vmovhpd  64(%rax), %xmm0, %xmm0
    vmovsd  120(%rax), %xmm1
    vmovhpd 176(%rax), %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0         /* V0 = V(i..i+3)   */
    vmovsd  232(%rax), %xmm1                    /* V(i+4)           */
    vperm2f128 $0x21, %ymm1, %ymm0, %ymm2       /* [V(i+2),V(i+3),V(i+4),0] */
    vshufpd $5, %ymm2, %ymm0, %ymm1             /* V1 = V(i+1..i+4) */

    vcmpltpd %ymm0, %ymm1, %ymm2                /* mask = V1 < V0   */
    vblendvpd %ymm2, %ymm3, %ymm8, %ymm0        /* f = mask?cand:1.0 */
    vminpd  %ymm8, %ymm0, %ymm0                 /* f<1?f:1          */
    vmovupd %ymm0, (%rdx,%rcx,8)

    addq    $224, %rax
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvloop

/* ------------------------------------------------------------------ */
/*  scalar remainder                                                   */
/* ------------------------------------------------------------------ */
.Ltail_chk:
    cmpq    %rdi, %rcx
    jge     .Lend

    .p2align 4
.Lsloop:
    vmovsd   88(%rax), %xmm0
    vsubsd  -24(%rax), %xmm0, %xmm0             /* P(i+1)-P(i-1) */
    vandpd  %xmm15, %xmm0, %xmm0                /* dp            */
    vmovsd  144(%rax), %xmm1
    vsubsd  -80(%rax), %xmm1, %xmm1             /* P(i+2)-P(i-2) */
    vandpd  %xmm15, %xmm1, %xmm1                /* dp2           */
    vmaxsd  %xmm10, %xmm1, %xmm1                /* den           */
    vdivsd  %xmm1, %xmm0, %xmm2                 /* b             */

    vmovsd   40(%rax), %xmm3                    /* gamc          */
    vmulsd   32(%rax), %xmm3, %xmm3             /* gamc*pres     */
    vdivsd  %xmm3, %xmm0, %xmm4                 /* z             */

    vsubsd  %xmm2, %xmm11, %xmm2                /* 0.85 - b      */
    vdivsd  %xmm12, %xmm2, %xmm2                /* a             */
    vminsd  %xmm8, %xmm2, %xmm2
    vmaxsd  %xmm9, %xmm2, %xmm2

    vsubsd  %xmm4, %xmm13, %xmm4                /* 0.75 - z      */
    vmulsd  %xmm14, %xmm4, %xmm4                /* fz            */
    vminsd  %xmm8, %xmm4, %xmm4
    vmaxsd  %xmm4, %xmm2, %xmm5                 /* cand          */

    vmovsd   64(%rax), %xmm6                    /* V(i+1)        */
    vcmpltsd  8(%rax), %xmm6, %xmm6             /* V(i+1) < V(i) */
    vblendvpd %xmm6, %xmm5, %xmm8, %xmm7
    vminsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lsloop

.Lend:
    vzeroupper
.Lret:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
.LC_tiny:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_010:
    .double 0.10
.LC_075:
    .double 0.75
.LC_two:
    .double 2.0
.LC_abs:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
