/* spark_faceflux -- x86-64 GNU as, AT&T syntax, System V ABI. SSE2 scalar.

   Fixed-size frame: 6 saved regs + 8 pad + 768 bytes scratch.
   Scratch map (relative to %rbp = %rsp after prologue):
      0: b1   8: b2  16: b3
     32: c1  40: c2  48: c3
     56: a1  64: a2  72: a3
     80: r   88: l   (flattened + limited pair for current cell/k)
     96: w1 104: w2 112: w3
    128: flat[c]
    160: L state = right[f-1]  (rho,u,v,w,p,g,re @ 160..208)
    224: R state = left[f]     (rho,u,v,w,p,g,re @ 224..272)
    288: EL   296: ER
    304: UL(5)  352: UR(5)
    400: FL(5)  448: FR(5)
    496: F(5) (Riemann result)
    544: uL-cL 552: uL+cL 560: uR-cR 568: uR+cR
    576: SL   584: SR   592: qs   600: ps   608: S
*/
    .section .rodata
    .align 16
.Lone:    .double 1.0
.Lzero:   .double 0.0
.L1e99:   .double 1e-99
.L1e36:   .double 1e-36
.Lp85:    .double 0.85
.Lp75:    .double 0.75
.Lquart:  .double 0.25
.Lfive:   .double 5.0
.Lseven:  .double 7.0
.Leleven: .double 11.0
.Lsix:    .double 6.0
.Lv12:    .double 12.0
.Lv13:    .double 13.0
.Lhalf:   .double 0.5
.Lpt1:    .double 0.1
.Lpt3:    .double 0.3
.Lpt6:    .double 0.6
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

spark_faceflux:
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $8, %rsp

    movsd  %xmm0, %xmm10                /* tiny */
    movsd  %xmm1, %xmm8                 /* smalldens */
    movsd  %xmm2, %xmm9                 /* smallpres */
    movsd  %xmm3, %xmm11                /* cvisc */
    movq   %rdi, %r12                   /* n */
    movq   %rsi, %r13                   /* q */
    movq   %rdx, %r14                   /* shock */
    movq   %rcx, %r15                   /* hybrid */
    movq   %r8,  %rbx                   /* flux */

    movsd  .Lsix(%rip), %xmm14          /* 6.0 */
    movsd  .Lv13(%rip), %xmm15          /* 13/12 */
    divsd  .Lv12(%rip), %xmm15

    subq   $768, %rsp
    movq   %rsp, %rbp                   /* scratch base */

    xorl   %r10d, %r10d                 /* f = 0 */
.Lface:
    leaq   (%r10,%r10,4), %rdi          /* rdi = 5f */

    /* ---------- cell A = f-1 : flattening ---------- */
    leaq   -2(%r10), %rdx               /* j = c-1 */
    movsd  .Lone(%rip), %xmm12          /* m = 1 */
    xorl   %ecx, %ecx
.LflatA:
    imulq  $56, %rdx, %rax
    addq   %r13, %rax
    addq   $224, %rax                   /* rax = base of cell j */
    movsd  88(%rax), %xmm0              /* p[j+1] */
    subsd  -24(%rax), %xmm0             /* - p[j-1] */
    andpd  .Labs(%rip), %xmm0           /* d1 */
    movsd  144(%rax), %xmm1             /* p[j+2] */
    subsd  -80(%rax), %xmm1             /* - p[j-2] */
    andpd  .Labs(%rip), %xmm1           /* d2 */
    movsd  .L1e99(%rip), %xmm2
    maxsd  %xmm1, %xmm2                 /* max(d2, 1e-99) */
    movsd  %xmm0, %xmm3
    divsd  %xmm2, %xmm3                 /* beta */
    movsd  40(%rax), %xmm4              /* gamma[j] */
    mulsd  32(%rax), %xmm4              /* * p[j] */
    divsd  %xmm4, %xmm0                 /* z */
    movsd  .Lp85(%rip), %xmm5
    subsd  %xmm3, %xmm5                 /* 0.85 - beta */
    movsd  .Lp85(%rip), %xmm6
    subsd  .Lp75(%rip), %xmm6           /* 0.85 - 0.75 */
    divsd  %xmm6, %xmm5
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm5
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm5                 /* first clamp */
    movsd  64(%rax), %xmm6              /* u[j+1] */
    comisd -48(%rax), %xmm6             /* u[j+1] < u[j-1] ? */
    jae    .LfAelse
    movsd  .Lp75(%rip), %xmm6
    subsd  %xmm0, %xmm6                 /* 0.75 - z */
    addsd  %xmm6, %xmm6                 /* /(0.75-0.25) */
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm6
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm6
    maxsd  %xmm6, %xmm5
    jmp    .LfAdone
.LfAelse:
    movsd  .Lone(%rip), %xmm5           /* g = 1 */
.LfAdone:
    minsd  %xmm5, %xmm12                /* m = min(m, g) */
    incq   %rdx
    incl   %ecx
    cmpl   $3, %ecx
    jl     .LflatA
    movsd  %xmm12, 128(%rbp)            /* flat[f-1] */

    /* ---------- cell A : right-biased state -> L block ---------- */
    imulq  $56, %r10, %rax
    leaq   56(%rax,%r13), %rdx          /* &s0 = cell f-3, var 0 */
    xorl   %r11d, %r11d
.LkA:
    movq   %r11, %rcx
    shlq   $3, %rcx
    movsd  (%rdx,%rcx,1), %xmm0         /* s0 */
    movsd  56(%rdx,%rcx,1), %xmm1       /* s1 */
    movsd  112(%rdx,%rcx,1), %xmm2      /* s2 */
    movsd  168(%rdx,%rcx,1), %xmm3      /* s3 */
    movsd  224(%rdx,%rcx,1), %xmm4      /* s4 */
    /* smoothness indicators */
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm0, %xmm7
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm7
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm7
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, (%rbp)                /* b1 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm1, %xmm7
    subsd  %xmm3, %xmm7
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, 8(%rbp)               /* b2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .Lquart(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 16(%rbp)              /* b3 */
    movsd  (%rbp), %xmm5
    subsd  16(%rbp), %xmm5
    andpd  .Labs(%rip), %xmm5           /* tau */
    movsd  (%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 32(%rbp)              /* c1 */
    movsd  8(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 40(%rbp)              /* c2 */
    movsd  16(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 48(%rbp)              /* c3 */
    /* right-biased weights d = (0.1, 0.6, 0.3) */
    movsd  32(%rbp), %xmm5
    mulsd  .Lpt1(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  .Lpt6(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  .Lpt3(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5                 /* asum */
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)              /* w1 */
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)             /* w2 */
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)             /* w3 */
    /* r = (w1*(2s0-7s1+11s2) + w2*(-s1+5s2+2s3) + w3*(2s2+5s3-s4))/6 */
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    mulsd  .Lseven(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6
    addsd  %xmm6, %xmm5
    mulsd  96(%rbp), %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Lfive(%rip), %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm1, %xmm6
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    mulsd  .Lfive(%rip), %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm4, %xmm6
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5                /* raw r */
    /* blend with flat */
    movsd  128(%rbp), %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lone(%rip), %xmm7
    subsd  128(%rbp), %xmm7
    mulsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 80(%rbp)              /* r */
    /* left-biased weights d = (0.3, 0.6, 0.1) */
    movsd  32(%rbp), %xmm5
    mulsd  .Lpt3(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  .Lpt6(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  .Lpt1(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)
    /* l = (w1*(-s0+5s1+2s2) + w2*(2s1+5s2-s3) + w3*(11s2-7s3+2s4))/6 */
    movsd  %xmm1, %xmm5
    mulsd  .Lfive(%rip), %xmm5
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm5
    subsd  %xmm0, %xmm5
    mulsd  96(%rbp), %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    movsd  %xmm2, %xmm7
    mulsd  .Lfive(%rip), %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm3, %xmm6
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6
    movsd  %xmm3, %xmm7
    mulsd  .Lseven(%rip), %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm4, %xmm7
    addsd  %xmm7, %xmm6
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5                /* raw l */
    movsd  128(%rbp), %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lone(%rip), %xmm7
    subsd  128(%rbp), %xmm7
    mulsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 88(%rbp)              /* l */
    /* limiter: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
    movsd  80(%rbp), %xmm5
    subsd  %xmm2, %xmm5
    movsd  %xmm2, %xmm6
    subsd  88(%rbp), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  .Lzero(%rip), %xmm6
    comisd %xmm6, %xmm5
    ja     .LkAok
    movsd  %xmm2, 80(%rbp)
    movsd  %xmm2, 88(%rbp)
.LkAok:
    movsd  80(%rbp), %xmm5
    movsd  %xmm5, 160(%rbp,%rcx,1)      /* right[f-1][k] */
    incl   %r11d
    cmpl   $7, %r11d
    jl     .LkA
    movsd  160(%rbp), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, 160(%rbp)             /* rho_L >= smalldens */
    movsd  192(%rbp), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 192(%rbp)             /* p_L >= smallpres */

    /* ---------- cell B = f : flattening ---------- */
    leaq   -1(%r10), %rdx               /* j = c-1 */
    movsd  .Lone(%rip), %xmm12
    xorl   %ecx, %ecx
.LflatB:
    imulq  $56, %rdx, %rax
    addq   %r13, %rax
    addq   $224, %rax
    movsd  88(%rax), %xmm0
    subsd  -24(%rax), %xmm0
    andpd  .Labs(%rip), %xmm0
    movsd  144(%rax), %xmm1
    subsd  -80(%rax), %xmm1
    andpd  .Labs(%rip), %xmm1
    movsd  .L1e99(%rip), %xmm2
    maxsd  %xmm1, %xmm2
    movsd  %xmm0, %xmm3
    divsd  %xmm2, %xmm3
    movsd  40(%rax), %xmm4
    mulsd  32(%rax), %xmm4
    divsd  %xmm4, %xmm0
    movsd  .Lp85(%rip), %xmm5
    subsd  %xmm3, %xmm5
    movsd  .Lp85(%rip), %xmm6
    subsd  .Lp75(%rip), %xmm6
    divsd  %xmm6, %xmm5
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm5
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm5
    movsd  64(%rax), %xmm6
    comisd -48(%rax), %xmm6
    jae    .LfBelse
    movsd  .Lp75(%rip), %xmm6
    subsd  %xmm0, %xmm6
    addsd  %xmm6, %xmm6
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm6
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm6
    maxsd  %xmm6, %xmm5
    jmp    .LfBdone
.LfBelse:
    movsd  .Lone(%rip), %xmm5
.LfBdone:
    minsd  %xmm5, %xmm12
    incq   %rdx
    incl   %ecx
    cmpl   $3, %ecx
    jl     .LflatB
    movsd  %xmm12, 128(%rbp)            /* flat[f] */

    /* ---------- cell B : left-biased state -> R block ---------- */
    imulq  $56, %r10, %rax
    leaq   112(%rax,%r13), %rdx         /* &s0 = cell f-2, var 0 */
    xorl   %r11d, %r11d
.LkB:
    movq   %r11, %rcx
    shlq   $3, %rcx
    movsd  (%rdx,%rcx,1), %xmm0
    movsd  56(%rdx,%rcx,1), %xmm1
    movsd  112(%rdx,%rcx,1), %xmm2
    movsd  168(%rdx,%rcx,1), %xmm3
    movsd  224(%rdx,%rcx,1), %xmm4
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm0, %xmm7
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm7
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm7
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, (%rbp)                /* b1 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm1, %xmm7
    subsd  %xmm3, %xmm7
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, 8(%rbp)               /* b2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .Lquart(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 16(%rbp)              /* b3 */
    movsd  (%rbp), %xmm5
    subsd  16(%rbp), %xmm5
    andpd  .Labs(%rip), %xmm5           /* tau */
    movsd  (%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 32(%rbp)              /* c1 */
    movsd  8(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 40(%rbp)              /* c2 */
    movsd  16(%rbp), %xmm6
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 48(%rbp)              /* c3 */
    movsd  32(%rbp), %xmm5
    mulsd  .Lpt1(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  .Lpt6(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  .Lpt3(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    mulsd  .Lseven(%rip), %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6
    addsd  %xmm6, %xmm5
    mulsd  96(%rbp), %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Lfive(%rip), %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm1, %xmm6
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    mulsd  .Lfive(%rip), %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm4, %xmm6
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5
    movsd  128(%rbp), %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lone(%rip), %xmm7
    subsd  128(%rbp), %xmm7
    mulsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 80(%rbp)              /* r */
    movsd  32(%rbp), %xmm5
    mulsd  .Lpt3(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  .Lpt6(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  .Lpt1(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)
    movsd  %xmm1, %xmm5
    mulsd  .Lfive(%rip), %xmm5
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm5
    subsd  %xmm0, %xmm5
    mulsd  96(%rbp), %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    movsd  %xmm2, %xmm7
    mulsd  .Lfive(%rip), %xmm7
    addsd  %xmm7, %xmm6
    subsd  %xmm3, %xmm6
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6
    movsd  %xmm3, %xmm7
    mulsd  .Lseven(%rip), %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm4, %xmm7
    addsd  %xmm7, %xmm6
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5
    movsd  128(%rbp), %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lone(%rip), %xmm7
    subsd  128(%rbp), %xmm7
    mulsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm6, 88(%rbp)              /* l */
    movsd  80(%rbp), %xmm5
    subsd  %xmm2, %xmm5
    movsd  %xmm2, %xmm6
    subsd  88(%rbp), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  .Lzero(%rip), %xmm6
    comisd %xmm6, %xmm5
    ja     .LkBok
    movsd  %xmm2, 80(%rbp)
    movsd  %xmm2, 88(%rbp)
.LkBok:
    movsd  88(%rbp), %xmm5
    movsd  %xmm5, 224(%rbp,%rcx,1)      /* left[f][k] */
    incl   %r11d
    cmpl   $7, %r11d
    jl     .LkB
    movsd  224(%rbp), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, 224(%rbp)             /* rho_R >= smalldens */
    movsd  256(%rbp), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 256(%rbp)             /* p_R >= smallpres */

    /* ---------- Riemann flux ---------- */
    /* E_L, U_L, F_L */
    movsd  160(%rbp), %xmm6             /* rhoL */
    movsd  168(%rbp), %xmm0             /* uL */
    movsd  176(%rbp), %xmm1             /* vL */
    movsd  184(%rbp), %xmm2             /* wL */
    movsd  %xmm0, %xmm3
    mulsd  %xmm0, %xmm3
    movsd  %xmm1, %xmm4
    mulsd  %xmm1, %xmm4
    addsd  %xmm4, %xmm3
    movsd  %xmm2, %xmm4
    mulsd  %xmm2, %xmm4
    addsd  %xmm4, %xmm3
    movsd  .Lhalf(%rip), %xmm5
    mulsd  %xmm6, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  208(%rbp), %xmm5             /* EL */
    movsd  %xmm5, 288(%rbp)
    movsd  %xmm6, 304(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 312(%rbp)
    movsd  %xmm7, 400(%rbp)
    mulsd  %xmm0, %xmm7
    addsd  192(%rbp), %xmm7
    movsd  %xmm7, 408(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm1, %xmm7
    movsd  %xmm7, 320(%rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 416(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm2, %xmm7
    movsd  %xmm7, 328(%rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 424(%rbp)
    movsd  %xmm5, 336(%rbp)
    addsd  192(%rbp), %xmm5
    mulsd  %xmm0, %xmm5
    movsd  %xmm5, 432(%rbp)
    /* E_R, U_R, F_R */
    movsd  224(%rbp), %xmm6             /* rhoR */
    movsd  232(%rbp), %xmm0             /* uR */
    movsd  240(%rbp), %xmm1             /* vR */
    movsd  248(%rbp), %xmm2             /* wR */
    movsd  %xmm0, %xmm3
    mulsd  %xmm0, %xmm3
    movsd  %xmm1, %xmm4
    mulsd  %xmm1, %xmm4
    addsd  %xmm4, %xmm3
    movsd  %xmm2, %xmm4
    mulsd  %xmm2, %xmm4
    addsd  %xmm4, %xmm3
    movsd  .Lhalf(%rip), %xmm5
    mulsd  %xmm6, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  272(%rbp), %xmm5             /* ER */
    movsd  %xmm5, 296(%rbp)
    movsd  %xmm6, 352(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 360(%rbp)
    movsd  %xmm7, 448(%rbp)
    mulsd  %xmm0, %xmm7
    addsd  256(%rbp), %xmm7
    movsd  %xmm7, 456(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm1, %xmm7
    movsd  %xmm7, 368(%rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 464(%rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm2, %xmm7
    movsd  %xmm7, 376(%rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, 472(%rbp)
    movsd  %xmm5, 384(%rbp)
    addsd  256(%rbp), %xmm5
    mulsd  %xmm0, %xmm5
    movsd  %xmm5, 480(%rbp)
    /* wave speeds */
    movsd  200(%rbp), %xmm0             /* gammaL */
    mulsd  192(%rbp), %xmm0
    divsd  160(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  168(%rbp), %xmm1
    movsd  %xmm1, %xmm2
    subsd  %xmm0, %xmm2
    addsd  %xmm0, %xmm1
    movsd  %xmm2, 544(%rbp)             /* uL-cL */
    movsd  %xmm1, 552(%rbp)             /* uL+cL */
    movsd  264(%rbp), %xmm0             /* gammaR */
    mulsd  256(%rbp), %xmm0
    divsd  224(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  232(%rbp), %xmm1
    movsd  %xmm1, %xmm2
    subsd  %xmm0, %xmm2
    addsd  %xmm0, %xmm1
    movsd  %xmm2, 560(%rbp)             /* uR-cR */
    movsd  %xmm1, 568(%rbp)             /* uR+cR */
    movsd  544(%rbp), %xmm0
    minsd  560(%rbp), %xmm0
    movsd  %xmm0, 576(%rbp)             /* SL */
    movsd  552(%rbp), %xmm0
    maxsd  568(%rbp), %xmm0
    movsd  %xmm0, 584(%rbp)             /* SR */

    /* degenerate state test: any of rho,p in (0, tiny) -> zero flux */
    movsd  160(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    .Lt1
    comisd .Lzero(%rip), %xmm0
    jbe    .Lt1
    jmp    .LzeroF
.Lt1:
    movsd  192(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    .Lt2
    comisd .Lzero(%rip), %xmm0
    jbe    .Lt2
    jmp    .LzeroF
.Lt2:
    movsd  224(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    .Lt3
    comisd .Lzero(%rip), %xmm0
    jbe    .Lt3
    jmp    .LzeroF
.Lt3:
    movsd  256(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    .Lt4
    comisd .Lzero(%rip), %xmm0
    jbe    .Lt4
    jmp    .LzeroF
.Lt4:
    testq  %r15, %r15                   /* hybrid != 0 ? */
    jz     .LcheckSL
    cmpq   $0, (%r14,%r10,8)            /* shock of cell f-1 */
    jne    .Lhll
    cmpq   $0, 8(%r14,%r10,8)           /* shock of cell f */
    jne    .Lhll
.LcheckSL:
    movsd  576(%rbp), %xmm0             /* SL */
    comisd .Lzero(%rip), %xmm0
    jae    .LuseFL                      /* SL >= 0 -> F_L */
    /* HLLC */
    movsd  224(%rbp), %xmm0             /* rhoR */
    mulsd  232(%rbp), %xmm0             /* * uR */
    movsd  584(%rbp), %xmm1             /* SR */
    subsd  232(%rbp), %xmm1
    mulsd  %xmm1, %xmm0                 /* rhoR*uR*(SR-uR) */
    movsd  160(%rbp), %xmm2
    mulsd  168(%rbp), %xmm2             /* rhoL*uL */
    movsd  576(%rbp), %xmm3
    subsd  168(%rbp), %xmm3
    mulsd  %xmm3, %xmm2                 /* rhoL*uL*(SL-uL) */
    subsd  %xmm2, %xmm0
    addsd  192(%rbp), %xmm0             /* + pL */
    subsd  256(%rbp), %xmm0             /* - pR */
    movsd  584(%rbp), %xmm4
    subsd  232(%rbp), %xmm4
    mulsd  224(%rbp), %xmm4             /* rhoR*(SR-uR) */
    movsd  576(%rbp), %xmm5
    subsd  168(%rbp), %xmm5
    mulsd  160(%rbp), %xmm5             /* rhoL*(SL-uL) */
    subsd  %xmm5, %xmm4
    divsd  %xmm4, %xmm0                 /* qs */
    movsd  160(%rbp), %xmm6
    mulsd  %xmm5, %xmm6                 /* rhoL*(SL-uL) */
    movsd  %xmm0, %xmm7
    subsd  168(%rbp), %xmm7             /* qs-uL */
    mulsd  %xmm6, %xmm7
    addsd  192(%rbp), %xmm7             /* ps */
    movsd  %xmm0, 592(%rbp)
    movsd  %xmm7, 600(%rbp)
    comisd .Lzero(%rip), %xmm0          /* qs < 0 ? */
    jb     .LtryR
    movsd  576(%rbp), %xmm3             /* S = SL */
    movsd  %xmm3, 608(%rbp)
    jmp    .LhllcL
.LtryR:
    movsd  584(%rbp), %xmm1             /* SR */
    comisd .Lzero(%rip), %xmm1
    jb     .LuseFR
    movsd  %xmm1, 608(%rbp)             /* S = SR */
    jmp    .LhllcR
.Lhll:
    movsd  576(%rbp), %xmm0             /* SL */
    comisd .Lzero(%rip), %xmm0
    ja     .LuseFL                      /* SL > 0 -> F_L */
    movsd  584(%rbp), %xmm0             /* SR */
    comisd .Lzero(%rip), %xmm0
    jb     .LuseFR                      /* SR < 0 -> F_R */
    /* HLL: F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL) */
    xorl   %ecx, %ecx
.Lhll5:
    movsd  584(%rbp), %xmm0
    mulsd  400(%rbp,%rcx,8), %xmm0      /* SR*FL[v] */
    movsd  576(%rbp), %xmm1
    mulsd  448(%rbp,%rcx,8), %xmm1      /* SL*FR[v] */
    subsd  %xmm1, %xmm0
    movsd  584(%rbp), %xmm1
    mulsd  576(%rbp), %xmm1             /* SR*SL */
    movsd  352(%rbp,%rcx,8), %xmm2      /* UR[v] */
    subsd  304(%rbp,%rcx,8), %xmm2      /* - UL[v] */
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    movsd  584(%rbp), %xmm1
    subsd  576(%rbp), %xmm1             /* SR-SL */
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 496(%rbp,%rcx,8)
    incq   %rcx
    cmpq   $5, %rcx
    jl     .Lhll5
    jmp    .Lvisc
.LzeroF:
    movq   $0, 496(%rbp)
    movq   $0, 504(%rbp)
    movq   $0, 512(%rbp)
    movq   $0, 520(%rbp)
    movq   $0, 528(%rbp)
    jmp    .Lvisc
.LuseFL:
    movsd  400(%rbp), %xmm0
    movsd  %xmm0, 496(%rbp)
    movsd  408(%rbp), %xmm0
    movsd  %xmm0, 504(%rbp)
    movsd  416(%rbp), %xmm0
    movsd  %xmm0, 512(%rbp)
    movsd  424(%rbp), %xmm0
    movsd  %xmm0, 520(%rbp)
    movsd  432(%rbp), %xmm0
    movsd  %xmm0, 528(%rbp)
    jmp    .Lvisc
.LuseFR:
    movsd  448(%rbp), %xmm0
    movsd  %xmm0, 496(%rbp)
    movsd  456(%rbp), %xmm0
    movsd  %xmm0, 504(%rbp)
    movsd  464(%rbp), %xmm0
    movsd  %xmm0, 512(%rbp)
    movsd  472(%rbp), %xmm0
    movsd  %xmm0, 520(%rbp)
    movsd  480(%rbp), %xmm0
    movsd  %xmm0, 528(%rbp)
    /* fall through */
.LhllcL:
    /* K = L: F[v] = F_L[v] + S*(Us_L[v] - U_L[v]) */
    movsd  608(%rbp), %xmm3             /* S */
    movsd  %xmm3, %xmm2
    subsd  592(%rbp), %xmm2             /* d = S - qs */
    movsd  %xmm3, %xmm4
    subsd  168(%rbp), %xmm4             /* S - uL */
    divsd  %xmm2, %xmm4                 /* (S-uL)/d */
    movsd  160(%rbp), %xmm5             /* rhoL */
    mulsd  %xmm4, %xmm5                 /* x0 */
    movsd  %xmm5, %xmm6
    subsd  304(%rbp), %xmm6
    mulsd  %xmm3, %xmm6
    addsd  400(%rbp), %xmm6
    movsd  %xmm6, 496(%rbp)             /* F0 */
    movsd  %xmm5, %xmm6
    mulsd  592(%rbp), %xmm6             /* x0*qs */
    movsd  160(%rbp), %xmm7
    mulsd  168(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  408(%rbp), %xmm6
    movsd  %xmm6, 504(%rbp)             /* F1 */
    movsd  %xmm5, %xmm6
    mulsd  176(%rbp), %xmm6             /* x0*vL */
    movsd  160(%rbp), %xmm7
    mulsd  176(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  416(%rbp), %xmm6
    movsd  %xmm6, 512(%rbp)             /* F2 */
    movsd  %xmm5, %xmm6
    mulsd  184(%rbp), %xmm6             /* x0*wL */
    movsd  160(%rbp), %xmm7
    mulsd  184(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  424(%rbp), %xmm6
    movsd  %xmm6, 520(%rbp)             /* F3 */
    movsd  336(%rbp), %xmm5             /* EL */
    movsd  %xmm3, %xmm6
    subsd  168(%rbp), %xmm6
    mulsd  %xmm6, %xmm5                 /* EL*(S-uL) */
    movsd  600(%rbp), %xmm6             /* ps */
    mulsd  592(%rbp), %xmm6             /* ps*qs */
    addsd  %xmm6, %xmm5
    movsd  192(%rbp), %xmm6             /* pL */
    mulsd  168(%rbp), %xmm6             /* pL*uL */
    subsd  %xmm6, %xmm5
    divsd  %xmm2, %xmm5                 /* Us4 */
    subsd  336(%rbp), %xmm5             /* - EL */
    mulsd  %xmm3, %xmm5
    addsd  432(%rbp), %xmm5
    movsd  %xmm5, 528(%rbp)             /* F4 */
    jmp    .Lvisc
.LhllcR:
    /* K = R: F[v] = F_R[v] + S*(Us_R[v] - U_R[v]) */
    movsd  608(%rbp), %xmm3             /* S */
    movsd  %xmm3, %xmm2
    subsd  592(%rbp), %xmm2             /* d = S - qs */
    movsd  %xmm3, %xmm4
    subsd  232(%rbp), %xmm4             /* S - uR */
    divsd  %xmm2, %xmm4
    movsd  224(%rbp), %xmm5             /* rhoR */
    mulsd  %xmm4, %xmm5
    movsd  %xmm5, %xmm6
    subsd  352(%rbp), %xmm6
    mulsd  %xmm3, %xmm6
    addsd  448(%rbp), %xmm6
    movsd  %xmm6, 496(%rbp)
    movsd  %xmm5, %xmm6
    mulsd  592(%rbp), %xmm6
    movsd  224(%rbp), %xmm7
    mulsd  232(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  456(%rbp), %xmm6
    movsd  %xmm6, 504(%rbp)
    movsd  %xmm5, %xmm6
    mulsd  240(%rbp), %xmm6
    movsd  224(%rbp), %xmm7
    mulsd  240(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  464(%rbp), %xmm6
    movsd  %xmm6, 512(%rbp)
    movsd  %xmm5, %xmm6
    mulsd  248(%rbp), %xmm6
    movsd  224(%rbp), %xmm7
    mulsd  248(%rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  472(%rbp), %xmm6
    movsd  %xmm6, 520(%rbp)
    movsd  384(%rbp), %xmm5             /* ER */
    movsd  %xmm3, %xmm6
    subsd  232(%rbp), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  600(%rbp), %xmm6
    mulsd  592(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  256(%rbp), %xmm6             /* pR */
    mulsd  232(%rbp), %xmm6
    subsd  %xmm6, %xmm5
    divsd  %xmm2, %xmm5
    subsd  384(%rbp), %xmm5
    mulsd  %xmm3, %xmm5
    addsd  480(%rbp), %xmm5
    movsd  %xmm5, 528(%rbp)
    /* fall through */
    /* ---------- artificial viscosity ---------- */
.Lvisc:
    leaq   (%r10,%r10,4), %rdi
    imulq  $56, %r10, %rax
    leaq   168(%rax,%r13), %rcx         /* cell A = f-1 base */
    movsd  8(%rcx), %xmm0               /* uA */
    subsd  64(%rcx), %xmm0              /* uA - uB = -(uB-uA) */
    movsd  .Lzero(%rip), %xmm4
    maxsd  %xmm4, %xmm0
    mulsd  %xmm11, %xmm0                /* nu */
    /* mass */
    movsd  (%rcx), %xmm1
    subsd  56(%rcx), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  496(%rbp), %xmm1
    movsd  %xmm1, (%rbx,%rdi,8)
    /* x-momentum */
    movsd  (%rcx), %xmm1
    mulsd  8(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  64(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  504(%rbp), %xmm1
    movsd  %xmm1, 8(%rbx,%rdi,8)
    /* y-momentum */
    movsd  (%rcx), %xmm1
    mulsd  16(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  72(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  512(%rbp), %xmm1
    movsd  %xmm1, 16(%rbx,%rdi,8)
    /* z-momentum */
    movsd  (%rcx), %xmm1
    mulsd  24(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  80(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  520(%rbp), %xmm1
    movsd  %xmm1, 24(%rbx,%rdi,8)
    /* energy */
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
    addsd  48(%rcx), %xmm1              /* 0.5*rhoA*keA + reA */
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
    addsd  104(%rcx), %xmm2             /* 0.5*rhoB*keB + reB */
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  528(%rbp), %xmm1
    movsd  %xmm1, 32(%rbx,%rdi,8)
    incq   %r10
    cmpq   %r12, %r10
    jle    .Lface

    addq   $776, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size spark_faceflux, .-spark_faceflux
