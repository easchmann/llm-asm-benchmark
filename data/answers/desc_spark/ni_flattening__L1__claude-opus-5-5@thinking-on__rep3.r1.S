    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    112(%rsi), %rsi          /* rsi -> cell 0 (q + 56*2) */

    movsd   .Labsmask(%rip), %xmm8   /* abs mask */
    movsd   .Ltiny(%rip), %xmm9      /* 1e-99 */
    movsd   .Lone(%rip), %xmm10      /* 1.0 */
    xorpd   %xmm11, %xmm11           /* 0.0 */
    movsd   .Lc085(%rip), %xmm12     /* 0.85 */
    movsd   .Lc010(%rip), %xmm13     /* 0.10 */
    movsd   .Lc075(%rip), %xmm14     /* 0.75 */
    movsd   .Lc050(%rip), %xmm15     /* 0.50 */

.Lloop:
    /* d1 = |p(i+1) - p(i-1)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm8, %xmm0

    /* d2 = max(|p(i+2) - p(i-2)|, 1e-99) */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1

    /* b = d1 / d2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    movapd  %xmm12, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm13, %xmm3
    minsd   %xmm10, %xmm3
    maxsd   %xmm11, %xmm3

    /* test u(i+1) < u(i), i.e. u(i) > u(i+1) */
    movsd   8(%rsi), %xmm4           /* u(i) */
    ucomisd 64(%rsi), %xmm4          /* compare with u(i+1) */
    jbe     .Lstore_one              /* not (u(i) > u(i+1)) or unordered */

    /* z = d1 / (gamma(i) * p(i)) */
    movsd   40(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    divsd   %xmm5, %xmm0

    /* t = min(1, (0.75 - z)/0.50) */
    movapd  %xmm14, %xmm6
    subsd   %xmm0, %xmm6
    divsd   %xmm15, %xmm6
    minsd   %xmm10, %xmm6

    /* f = max(a, t); flat = min(1, f) */
    maxsd   %xmm3, %xmm6
    minsd   %xmm10, %xmm6
    movsd   %xmm6, (%rdx)
    jmp     .Lnext

.Lstore_one:
    movsd   %xmm10, (%rdx)

.Lnext:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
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
