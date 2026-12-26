    .text
    .globl ni_flattening
    .type ni_flattening, @function
/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
   Per cell: 7 doubles = 56 bytes.
   u (x-velocity) at +8, p (pressure) at +32, gamma at +40. */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    addq    $112, %rsi                  /* rsi -> cell 0 */

    movsd   .Labsmask(%rip), %xmm15     /* abs mask */
    movsd   .Ltiny(%rip), %xmm14        /* 1e-99 */
    movsd   .Lone(%rip), %xmm13         /* 1.0 */
    pxor    %xmm12, %xmm12              /* 0.0 */
    movsd   .Lc085(%rip), %xmm11        /* 0.85 */
    movsd   .Lc010(%rip), %xmm10        /* 0.10 */
    movsd   .Lc075(%rip), %xmm9         /* 0.75 */
    movsd   .Lc050(%rip), %xmm8         /* 0.50 */

    xorl    %eax, %eax
.Lloop:
    /* d1 = |p(i+1) - p(i-1)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm15, %xmm0
    /* d2 = |p(i+2) - p(i-2)|, then max(d2, 1e-99) */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1
    /* b = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movapd  %xmm11, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm10, %xmm3
    minsd   %xmm13, %xmm3
    maxsd   %xmm12, %xmm3
    /* f = 1 */
    movapd  %xmm13, %xmm4
    /* branch: u(i+1) < u(i) */
    movsd   64(%rsi), %xmm5
    ucomisd 8(%rsi), %xmm5
    jp      .Lskip
    jae     .Lskip
    /* z = d1 / (gamma(i) * p(i)) */
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    divsd   %xmm6, %xmm0
    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movapd  %xmm9, %xmm7
    subsd   %xmm0, %xmm7
    divsd   %xmm8, %xmm7
    minsd   %xmm13, %xmm7
    maxsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm4
.Lskip:
    minsd   %xmm13, %xmm4
    movsd   %xmm4, (%rdx,%rax,8)

    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
