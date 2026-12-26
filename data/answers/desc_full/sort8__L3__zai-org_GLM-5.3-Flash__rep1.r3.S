/*
 * sort8(long n, long *a)
 * Sorts each consecutive group of 8 longs of a into ascending order, in place.
 *
 * Strategy: for each group of 8, keep the elements in eight registers and
 * apply the classical 19-comparator sorting network for 8 elements:
 *   stage 1: (0,1)(2,3)(4,5)(6,7)
 *   stage 2: (0,2)(1,3)(4,6)(5,7)
 *   stage 3: (1,2)(5,6)
 *   stage 4: (0,4)(1,5)(2,6)(3,7)
 *   stage 5: (2,4)(3,5)
 *   stage 6: (1,2)(3,4)(5,6)
 * Each comparator is a signed 64-bit compare-exchange done with one
 * compare and two conditional moves (no memory traffic, no SIMD).
 *
 * Register map inside one group:
 *   a0=%rax  a1=%rcx  a2=%rdx  a3=%r8  a4=%r9  a5=%rdi  a6=%rsi  a7=%r12
 *   group pointer %r10, group counter %r11, compare-exchange temp %r13.
 * Only %r12 and %r13 are callee-saved; they are pushed and popped.
 */

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4

/*
 * CEX x, y: after this sequence, value(x) <= value(y).
 *   t = y
 *   flags = x - y  (signed)
 *   if x > y:  y = x ;  x = t (old y)   i.e. the pair is swapped
 */
    .macro CEX x, y
    movq    \y, %r13
    cmpq    \y, \x
    cmovg   \x, \y
    cmovg   %r13, \x
    .endm

sort8:
    movq    %rsi, %r10              /* r10 = a */
    movq    %rdi, %r11              /* r11 = n */
    shrq    $3, %r11                /* r11 = number of 8-element groups */
    pushq   %r12
    pushq   %r13
.Lloop:
    movq    (%r10),  %rax
    movq    8(%r10),  %rcx
    movq    16(%r10), %rdx
    movq    24(%r10), %r8
    movq    32(%r10), %r9
    movq    40(%r10), %rdi
    movq    48(%r10), %rsi
    movq    56(%r10), %r12

    /* stage 1: (0,1) (2,3) (4,5) (6,7) */
    CEX     %rax, %rcx
    CEX     %rdx, %r8
    CEX     %r9,  %rdi
    CEX     %rsi, %r12

    /* stage 2: (0,2) (1,3) (4,6) (5,7) */
    CEX     %rax, %rdx
    CEX     %rcx, %r8
    CEX     %r9,  %rsi
    CEX     %rdi, %r12

    /* stage 3: (1,2) (5,6) */
    CEX     %rcx, %rdx
    CEX     %rdi, %rsi

    /* stage 4: (0,4) (1,5) (2,6) (3,7) */
    CEX     %rax, %r9
    CEX     %rcx, %rdi
    CEX     %rdx, %rsi
    CEX     %r8,  %r12

    /* stage 5: (2,4) (3,5) */
    CEX     %rdx, %r9
    CEX     %r8,  %rdi

    /* stage 6: (1,2) (3,4) (5,6) */
    CEX     %rcx, %rdx
    CEX     %r8,  %r9
    CEX     %rdi, %rsi

    movq    %rax, (%r10)
    movq    %rcx,  8(%r10)
    movq    %rdx, 16(%r10)
    movq    %r8,  24(%r10)
    movq    %r9,  32(%r10)
    movq    %rdi, 40(%r10)
    movq    %rsi, 48(%r10)
    movq    %r12, 56(%r10)

    addq    $64, %r10
    subq    $1, %r11
    jne     .Lloop

    popq    %r13
    popq    %r12
    ret
.Lend:
    .size   sort8, .Lend-sort8
