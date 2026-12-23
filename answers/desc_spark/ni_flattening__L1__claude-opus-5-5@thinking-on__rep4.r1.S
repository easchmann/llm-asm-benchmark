    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
   Cell i starts at q + 56*(i+2). Field offsets: u = 8, p = 32, gamma = 40. */
ni_flattening:
    lea     112(%rsi), %rax             /* pointer to cell 0 */
    xor     %ecx, %ecx

    movapd  .Labsmask(%rip), %xmm8
    movsd   .Ltiny(%rip),    %xmm9
    movsd   .Lone(%rip),     %xmm10
    xorpd   %xmm11, %xmm11              /* 0.0 */
    movsd   .L085(%rip),     %xmm12
    movsd   .L010(%rip),     %xmm13
    movsd   .L075(%rip),     %xmm14
    movsd   .L050(%rip),     %xmm15

.Lloop:
    /* d1 = |p(i+1) - p(i-1)| */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm8, %xmm0

    /* d2 = |p(i+2) - p(i-2)|, then max(d2, 1e-99) */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1

    /* b = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = d1 / (gamma(i) * p(i)) */
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movapd  %xmm12, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm10, %xmm5
    maxsd   %xmm11, %xmm5

    /* f = 1 */
    movapd  %xmm10, %xmm6

    /* test: u(i+1) < u(i) */
    movsd   8(%rax), %xmm7              /* u(i) */
    ucomisd 64(%rax), %xmm7             /* compare u(i) with u(i+1) */
    jbe     .Lskip                      /* skip unless u(i) > u(i+1) */

    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movapd  %xmm14, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm15, %xmm6
    minsd   %xmm10, %xmm6
    maxsd   %xmm5, %xmm6

.Lskip:
    /* flat(i) = min(1, f) */
    minsd   %xmm10, %xmm6
    movsd   %xmm6, (%rdx,%rcx,8)

    add     $56, %rax
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .balign 16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.L085:
    .double 0.85
.L010:
    .double 0.10
.L075:
    .double 0.75
.L050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
