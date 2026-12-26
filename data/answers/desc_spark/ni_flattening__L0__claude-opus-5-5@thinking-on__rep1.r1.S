    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rsi          /* pointer to cell 0 */
    movsd   .Lone(%rip), %xmm9       /* 1.0 */
    xorpd   %xmm10, %xmm10           /* 0.0 */
    movapd  .Labsmask(%rip), %xmm11  /* abs mask */
    movsd   .Ltiny(%rip), %xmm12     /* 1e-99 */
    movsd   .Lc085(%rip), %xmm13     /* 0.85 */
    movsd   .Lc075(%rip), %xmm14     /* 0.75 */
    movsd   .Lc01(%rip), %xmm15      /* 0.10 */
.Lloop:
    /* dp = |P(i+1) - P(i-1)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm11, %xmm0
    /* dp2 = |P(i+2) - P(i-2)|, max with 1e-99 */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm11, %xmm1
    maxsd   %xmm12, %xmm1
    /* b = dp / dp2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = dp / (gamc * pres) */
    movsd   40(%rsi), %xmm3
    mulsd   32(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* a = clamp((0.85 - b)/0.10) */
    movapd  %xmm13, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm15, %xmm5
    minsd   %xmm9, %xmm5
    maxsd   %xmm10, %xmm5
    /* f = 1.0 */
    movapd  %xmm9, %xmm6
    /* test velx(i+1) < velx(i) */
    movsd   8(%rsi), %xmm7
    ucomisd 64(%rsi), %xmm7
    jbe     .Lstore
    movapd  %xmm14, %xmm8
    subsd   %xmm4, %xmm8
    divsd   .Lc05(%rip), %xmm8
    minsd   %xmm9, %xmm8
    maxsd   %xmm8, %xmm5             /* a > fz ? a : fz */
    movapd  %xmm5, %xmm6
.Lstore:
    minsd   %xmm9, %xmm6
    movsd   %xmm6, (%rdx)
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc01:
    .double 0.10
.Lc05:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
