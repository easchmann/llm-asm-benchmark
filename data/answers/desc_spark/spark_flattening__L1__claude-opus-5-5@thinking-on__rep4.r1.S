    .text
    .globl spark_flattening
    .type spark_flattening, @function
/* void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */
spark_flattening:
    /* constants */
    movsd   .LC085(%rip), %xmm8        /* 0.85 */
    movsd   .LC075(%rip), %xmm10       /* 0.75 */
    movapd  %xmm8, %xmm9
    subsd   %xmm10, %xmm9              /* 0.85 - 0.75 */
    movapd  %xmm10, %xmm11
    subsd   .LC025(%rip), %xmm11       /* 0.75 - 0.25 */
    movsd   .LC1(%rip), %xmm12         /* 1.0 */
    movsd   .LCtiny(%rip), %xmm13      /* 1e-99 */
    xorpd   %xmm14, %xmm14             /* 0.0 */
    pcmpeqd %xmm15, %xmm15
    psrlq   $1, %xmm15                 /* abs mask */

    xorl    %ecx, %ecx                 /* i = 0 */
.Louter:
    /* r8 = address of cell j = i-1  ->  q + 56*(i+2) */
    imulq   $56, %rcx, %r8
    leaq    112(%rsi,%r8), %r8
    movapd  %xmm12, %xmm7              /* m = 1 */
    movl    $3, %r9d
.Linner:
    /* d1 = |p(j+1) - p(j-1)| */
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm15, %xmm0
    /* d2 = max(|p(j+2) - p(j-2)|, 1e-99) */
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm13, %xmm1
    /* beta = d1 / d2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = d1 / (gamma(j)*p(j)) */
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* f = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
    movapd  %xmm8, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm9, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm14, %xmm5
    /* g = min(1, (0.75-z)/(0.75-0.25)); fg = max(f,g) */
    movapd  %xmm10, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm12, %xmm6
    maxsd   %xmm6, %xmm5
    /* if not (u(j+1) < u(j-1)) then f = 1 */
    movsd   64(%r8), %xmm0             /* u(j+1) */
    movsd   -48(%r8), %xmm1            /* u(j-1) */
    ucomisd %xmm0, %xmm1               /* compare u(j-1) with u(j+1) */
    ja      1f                         /* u(j-1) > u(j+1) */
    movapd  %xmm12, %xmm5
1:
    minsd   %xmm5, %xmm7               /* m = min(m, f) */
    addq    $56, %r8
    decl    %r9d
    jnz     .Linner

    movsd   %xmm7, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC025:  .double 0.25
.LC1:    .double 1.0
.LCtiny: .double 1e-99

    .section .note.GNU-stack,"",@progbits
