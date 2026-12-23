    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lone:
    .double 1.0
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  .Labsmask(%rip), %xmm8
    movsd   .Ltiny(%rip), %xmm9
    movsd   .Lc085(%rip), %xmm10
    movsd   .Lc010(%rip), %xmm11
    movsd   .Lone(%rip), %xmm12
    movsd   .Lc075(%rip), %xmm13
    movsd   .Lc050(%rip), %xmm14
    xorpd   %xmm15, %xmm15

    addq    $112, %rsi              /* r = q + 56*(0+2) */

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
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm11, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm15, %xmm3
    /* f = 1 */
    movapd  %xmm12, %xmm4
    /* test: u(i+1) < u(i) */
    movsd   8(%rsi), %xmm5
    ucomisd 64(%rsi), %xmm5
    jbe     .Lskip
    /* z = d1 / (gamma*p) */
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7
    /* f = max(a, min(1, (0.75 - z)/0.5)) */
    movapd  %xmm13, %xmm6
    subsd   %xmm7, %xmm6
    divsd   %xmm14, %xmm6
    minsd   %xmm12, %xmm6
    maxsd   %xmm3, %xmm6
    movapd  %xmm6, %xmm4
.Lskip:
    minsd   %xmm12, %xmm4
    movsd   %xmm4, (%rdx)
    addq    $8, %rdx
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
