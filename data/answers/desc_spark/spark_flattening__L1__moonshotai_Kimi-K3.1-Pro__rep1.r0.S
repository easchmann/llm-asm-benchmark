    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    /* Form 0.85 - 0.75 once, using double-precision arithmetic. */
    movsd   .Lc085(%rip), %xmm15
    subsd   .Lc075(%rip), %xmm15

    /* r8 points to cell i-1; initially this is cell -1. */
    leaq    112(%rsi), %r8

.Louter_loop:
    movsd   .Lone(%rip), %xmm5       /* m = 1 */
    movq    %r8, %r9                 /* r9 points to the current cell j */
    movl    $3, %r10d

.Linner_loop:
    /* d1 = abs(p[j+1] - p[j-1]) */
    movsd   88(%r9), %xmm0
    subsd   -24(%r9), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    /* d2 = abs(p[j+2] - p[j-2]) */
    movsd   144(%r9), %xmm1
    subsd   -80(%r9), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    /* beta = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* f = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm15, %xmm3
    minsd   .Lone(%rip), %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3

    /*
       Compare u[j-1] with u[j+1].  The jbe branch also handles an
       unordered comparison as a false "<" condition.
    */
    movsd   -48(%r9), %xmm4
    ucomisd 64(%r9), %xmm4
    jbe     .Lvelocity_not_decreasing

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   40(%r9), %xmm1
    mulsd   32(%r9), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* f = max(f, min(1, (0.75-z)/(0.75-0.25))) */
    movsd   .Lc075(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   .Lchalf(%rip), %xmm4
    minsd   .Lone(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    jmp     .Lupdate_minimum

.Lvelocity_not_decreasing:
    movsd   .Lone(%rip), %xmm3

.Lupdate_minimum:
    minsd   %xmm3, %xmm5             /* m = min(m, f) */

    addq    $56, %r9                 /* next cell j */
    decl    %r10d
    jne     .Linner_loop

    movsd   %xmm5, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8                 /* next i: advance its j=i-1 cell */
    decq    %rdi
    jne     .Louter_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lchalf:
    .double 0.5
.Ltiny:
    .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
