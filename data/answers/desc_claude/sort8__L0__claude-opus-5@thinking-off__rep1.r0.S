    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 *
 * Sorts each consecutive group of 8 longs with the given 19-comparator network.
 */

/* macro: compare-exchange elements held in registers A (low idx) and B (high idx) */
.macro CEX a, b
    movq    \a, %rax
    movq    \b, %rdx
    cmpq    %rdx, %rax          /* compare a with b */
    cmovg   %rdx, \a            /* if a > b: a = b   */
    cmovg   %rax, \b            /* if a > b: b = old a */
.endm

sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorq    %rcx, %rcx              /* g = 0 */

.Lloop:
    /* load v[0..7] into rbx,rbp,r8,r9,r10,r11,r12,r13 */
    movq    (%rsi,%rcx,8),  %rbx    /* v0 */
    movq    8(%rsi,%rcx,8), %rbp    /* v1 */
    movq    16(%rsi,%rcx,8), %r8    /* v2 */
    movq    24(%rsi,%rcx,8), %r9    /* v3 */
    movq    32(%rsi,%rcx,8), %r10   /* v4 */
    movq    40(%rsi,%rcx,8), %r11   /* v5 */
    movq    48(%rsi,%rcx,8), %r12   /* v6 */
    movq    56(%rsi,%rcx,8), %r13   /* v7 */

    /* layer 1 */
    CEX     %rbx, %rbp              /* 0,1 */
    CEX     %r8,  %r9               /* 2,3 */
    CEX     %r10, %r11              /* 4,5 */
    CEX     %r12, %r13              /* 6,7 */

    /* layer 2 */
    CEX     %rbx, %r8               /* 0,2 */
    CEX     %rbp, %r9               /* 1,3 */
    CEX     %r10, %r12              /* 4,6 */
    CEX     %r11, %r13              /* 5,7 */

    /* layer 3 */
    CEX     %rbp, %r8               /* 1,2 */
    CEX     %r11, %r12              /* 5,6 */

    /* layer 4 */
    CEX     %rbx, %r10              /* 0,4 */
    CEX     %r9,  %r13              /* 3,7 */

    /* layer 5 */
    CEX     %rbp, %r11              /* 1,5 */
    CEX     %r8,  %r12              /* 2,6 */

    /* layer 6 */
    CEX     %rbp, %r10              /* 1,4 */
    CEX     %r9,  %r12              /* 3,6 */

    /* layer 7 */
    CEX     %r8,  %r10              /* 2,4 */
    CEX     %r9,  %r11              /* 3,5 */

    /* layer 8 */
    CEX     %r9,  %r10              /* 3,4 */

    /* store back */
    movq    %rbx, (%rsi,%rcx,8)
    movq    %rbp, 8(%rsi,%rcx,8)
    movq    %r8,  16(%rsi,%rcx,8)
    movq    %r9,  24(%rsi,%rcx,8)
    movq    %r10, 32(%rsi,%rcx,8)
    movq    %r11, 40(%rsi,%rcx,8)
    movq    %r12, 48(%rsi,%rcx,8)
    movq    %r13, 56(%rsi,%rcx,8)

    addq    $8, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
