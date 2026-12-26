    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rsi          /* point to cell 0 */
    xorl    %eax, %eax
    movapd  .Labsmask(%rip), %xmm10  /* abs mask */
    movsd   .Lone(%rip), %xmm11      /* 1.0 */
    xorpd   %xmm12, %xmm12           /* 0.0 */
    movsd   .Ltiny(%rip), %xmm13     /* 1e-99 */
.Lloop:
    /* dp = |P(i+1) - P(i-1)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm10, %xmm0
    /* dp2 = |P(i+2) - P(i-2)| */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm10, %xmm1
    /* dp2 = dp2 > 1e-99 ? dp2 : 1e-99 */
    maxsd   %xmm13, %xmm1
    /* b = dp / dp2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = dp / (gamma * p) */
    movsd   40(%rsi), %xmm3
    mulsd   32(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* a = (0.85 - b) / 0.10, clamp to [0,1] */
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   %xmm11, %xmm5
    maxsd   %xmm12, %xmm5
    /* f = 1.0 */
    movapd  %xmm11, %xmm7
    /* test: U(i+1) < U(i) */
    movsd   8(%rsi), %xmm8
    ucomisd 64(%rsi), %xmm8
    jbe     .Lstore
    movsd   .Lc075(%rip), %xmm9
    subsd   %xmm4, %xmm9
    divsd   .Lhalf(%rip), %xmm9
    minsd   %xmm11, %xmm9
    maxsd   %xmm9, %xmm5             /* a > fz ? a : fz */
    movapd  %xmm5, %xmm7
.Lstore:
    minsd   %xmm11, %xmm7
    movsd   %xmm7, (%rdx,%rax,8)
    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lhalf:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
