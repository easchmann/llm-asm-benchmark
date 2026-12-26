/* sort8(n, a): in-place ascending sort of every consecutive group of 8 longs.
 *
 * System V AMD64 ABI: rdi = n (positive multiple of 8), rsi = a (pointer).
 * The reference 19-comparator network sorts each block of 8 longs ascending,
 * so the code below applies exactly that network to every 64-byte block.
 *
 * Note: this file is preprocessed, so comments use C syntax (no leading '#').
 */

        .text
        .p2align 4
        .globl  sort8
        .type   sort8, @function

/* cswap(ra, rb): sort the pair of registers low-to-high (ra <= rb after).
   ra must hold the element at the lower address (irrelevant for sorting,
   it only controls which value ends where).  Neither operand may be %rax,
   which is used as scratch.  Safe for both signed and unsigned comparison. */
        .macro  cswap ra, rb
        movq    \ra, %rax
        cmpq    \rb, \ra
        cmovg   \rb, \ra
        cmovg   %rax, \rb
        .endm

sort8:
        leaq    (%rsi,%rdi,8), %rdi            /* end = a + n            */

        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        cmpq    %rdi, %rsi
        jae     .Ldone                         /* nothing to do (n <= 0) */

        .p2align 4
.Lloop:
        /* load v[0..7] of the current group */
        movq    (%rsi),   %r8                  /* v0 */
        movq    8(%rsi),  %r9                  /* v1 */
        movq    16(%rsi), %r10                 /* v2 */
        movq    24(%rsi), %r11                 /* v3 */
        movq    32(%rsi), %r12                 /* v4 */
        movq    40(%rsi), %r13                 /* v5 */
        movq    48(%rsi), %r14                 /* v6 */
        movq    56(%rsi), %r15                 /* v7 */

        /* 19 comparators of the network, in table order */
        cswap   %r8,  %r9                      /* (0,1) */
        cswap   %r10, %r11                     /* (2,3) */
        cswap   %r12, %r13                     /* (4,5) */
        cswap   %r14, %r15                     /* (6,7) */

        cswap   %r8,  %r10                     /* (0,2) */
        cswap   %r9,  %r11                     /* (1,3) */
        cswap   %r12, %r14                     /* (4,6) */
        cswap   %r13, %r15                     /* (5,7) */

        cswap   %r9,  %r10                     /* (1,2) */
        cswap   %r13, %r14                     /* (5,6) */

        cswap   %r8,  %r12                     /* (0,4) */
        cswap   %r11, %r15                     /* (3,7) */
        cswap   %r9,  %r13                     /* (1,5) */
        cswap   %r10, %r14                     /* (2,6) */

        cswap   %r9,  %r12                     /* (1,4) */
        cswap   %r11, %r14                     /* (3,6) */
        cswap   %r10, %r12                     /* (2,4) */
        cswap   %r11, %r13                     /* (3,5) */
        cswap   %r11, %r12                     /* (3,4) */

        /* store the sorted group back */
        movq    %r8,  (%rsi)
        movq    %r9,  8(%rsi)
        movq    %r10, 16(%rsi)
        movq    %r11, 24(%rsi)
        movq    %r12, 32(%rsi)
        movq    %r13, 40(%rsi)
        movq    %r14, 48(%rsi)
        movq    %r15, 56(%rsi)

        addq    $64, %rsi
        cmpq    %rdi, %rsi
        jb      .Lloop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
