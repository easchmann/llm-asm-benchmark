    .text
    .globl spark_flattening
    .type spark_flattening, @function
/* void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */
spark_flattening:
    leaq    112(%rsi), %rax          /* p -> cell ii = -1 */
    movq    $-1, %rcx                /* ii = -1 */

    movapd  .Labsmask(%rip), %xmm11
    movsd   .Ltiny(%rip), %xmm12     /* 1e-99 */
    movsd   .Lc085(%rip), %xmm13     /* 0.85 */
    movapd  %xmm13, %xmm14
    subsd   .Lc075(%rip), %xmm14     /* 0.85 - 0.75 */
    movsd   .Lc075(%rip), %xmm15     /* 0.75 */
    movsd   .Lone(%rip), %xmm7       /* 1.0 */
    xorpd   %xmm6, %xmm6             /* 0.0 */
    movsd   .Lhalf(%rip), %xmm5      /* 0.75 - 0.25 = 0.5 */
    movapd  %xmm7, %xmm8
    movapd  %xmm7, %xmm9
    movapd  %xmm7, %xmm10

.Lloop:
    /* ad = |P(ii+1) - P(ii-1)| */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm11, %xmm0
    /* den = max(|P(ii+2) - P(ii-2)|, 1e-99) */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm11, %xmm1
    maxsd   %xmm12, %xmm1
    /* beta = ad / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = ad / (gamc * p) */
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* f = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
    movapd  %xmm13, %xmm1
    subsd   %xmm2, %xmm1
    divsd   %xmm14, %xmm1
    minsd   %xmm7, %xmm1
    maxsd   %xmm6, %xmm1
    /* shock test: V(ii+1) < V(ii-1) */
    movsd   64(%rax), %xmm2          /* V(ii+1) */
    movsd   -48(%rax), %xmm3         /* V(ii-1) */
    ucomisd %xmm2, %xmm3
    ja      .Lshock
    movapd  %xmm7, %xmm1             /* f = 1.0 */
    jmp     .Lhavef
.Lshock:
    movapd  %xmm15, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm5, %xmm3
    minsd   %xmm7, %xmm3             /* fz = min(fz, 1) */
    maxsd   %xmm3, %xmm1             /* f = f > fz ? f : fz */
.Lhavef:
    movapd  %xmm9, %xmm8
    movapd  %xmm10, %xmm9
    movapd  %xmm1, %xmm10

    testq   %rcx, %rcx
    jle     .Lnext
    movapd  %xmm7, %xmm0             /* m = 1.0 */
    minsd   %xmm8, %xmm0
    minsd   %xmm9, %xmm0
    minsd   %xmm10, %xmm0
    movsd   %xmm0, -8(%rdx,%rcx,8)   /* flat[ii-1] */
.Lnext:
    incq    %rcx
    addq    $56, %rax
    cmpq    %rdi, %rcx
    jle     .Lloop
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
