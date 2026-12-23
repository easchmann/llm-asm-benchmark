    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          /* pointer to cell 0 */
    xorl    %ecx, %ecx
    movapd  .Labsmask(%rip), %xmm8
    movsd   .Lone(%rip), %xmm9
    movsd   .Ltiny(%rip), %xmm10
    xorpd   %xmm11, %xmm11           /* 0.0 */
.Lloop:
    /* d1 = |p(i+1) - p(i-1)| */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm8, %xmm0
    /* d2 = |p(i+2) - p(i-2)| */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm10, %xmm1            /* max(d2, 1e-99) */
    /* b = d1 / max(d2,1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    movsd   .L085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .L010(%rip), %xmm3
    minsd   %xmm9, %xmm3
    maxsd   %xmm11, %xmm3
    /* f = 1 */
    movapd  %xmm9, %xmm4
    /* test: u(i+1) < u(i) */
    movsd   8(%rax), %xmm5           /* u(i) */
    ucomisd 64(%rax), %xmm5          /* compare u(i) with u(i+1) */
    jbe     .Lskip                   /* skip unless u(i) > u(i+1) */
    /* z = d1 / (gamma(i)*p(i)) */
    movsd   40(%rax), %xmm6
    mulsd   32(%rax), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7
    /* t = min(1, (0.75 - z)/0.50) */
    movsd   .L075(%rip), %xmm6
    subsd   %xmm7, %xmm6
    divsd   .L050(%rip), %xmm6
    minsd   %xmm9, %xmm6
    /* f = max(a, t) */
    maxsd   %xmm3, %xmm6
    movapd  %xmm6, %xmm4
.Lskip:
    minsd   %xmm9, %xmm4
    movsd   %xmm4, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.L085:
    .double 0.85
.L010:
    .double 0.10
.L075:
    .double 0.75
.L050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
