    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *
 * rdi = n  (positive multiple of 8)
 * rsi = a
 *
 * Sorts each consecutive group of 8 longs into ascending order.
 *
 * Implementation: branchless optimal 19-comparator sorting network
 * for 8 inputs, using cmov.  Values live in r8..r15 which map to
 * network wires 0..7:
 *
 *   wire0 -> r8    wire4 -> r12
 *   wire1 -> r9    wire5 -> r13
 *   wire2 -> r10   wire6 -> r14
 *   wire3 -> r11   wire7 -> r15
 *
 * A comparator (x,y) means: lo -> x, hi -> y.
 * Realized as:
 *   mov  x, tmp
 *   cmp  y, x          ; flags from (x - y)
 *   cmovg y, x         ; x > y  ->  x = y   (x becomes min)
 *   cmovg tmp, y       ; x > y  ->  y = old x (y becomes max)
 */

/* macro: branchless compare-exchange of two 64-bit GPRs */
.macro CSWAP lo, hi
    movq    \lo, %rax
    cmpq    \hi, \lo
    cmovgq  \hi, \lo
    cmovgq  %rax, \hi
.endm

sort8:
    /* n is a positive multiple of 8, so there is at least one group. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx          /* rbx = current group pointer */
    shrq    $3, %rdi            /* rdi = number of groups = n / 8 */
    movq    %rdi, %rbp          /* rbp = groups remaining */

.Lgroup:
    /* ---- load the 8 elements ---- */
    movq     0(%rbx), %r8
    movq     8(%rbx), %r9
    movq    16(%rbx), %r10
    movq    24(%rbx), %r11
    movq    32(%rbx), %r12
    movq    40(%rbx), %r13
    movq    48(%rbx), %r14
    movq    56(%rbx), %r15

    /* ---- layer 1: (0,1) (2,3) (4,5) (6,7) ---- */
    CSWAP   %r8,  %r9
    CSWAP   %r10, %r11
    CSWAP   %r12, %r13
    CSWAP   %r14, %r15

    /* ---- layer 2: (0,2) (1,3) (4,6) (5,7) ---- */
    CSWAP   %r8,  %r10
    CSWAP   %r9,  %r11
    CSWAP   %r12, %r14
    CSWAP   %r13, %r15

    /* ---- layer 3: (1,2) (5,6) (0,4) (3,7) ---- */
    CSWAP   %r9,  %r10
    CSWAP   %r13, %r14
    CSWAP   %r8,  %r12
    CSWAP   %r11, %r15

    /* ---- layer 4: (1,5) (2,6) ---- */
    CSWAP   %r9,  %r13
    CSWAP   %r10, %r14

    /* ---- layer 5: (1,4) (3,6) ---- */
    CSWAP   %r9,  %r12
    CSWAP   %r11, %r14

    /* ---- layer 6: (2,4) (3,5) ---- */
    CSWAP   %r10, %r12
    CSWAP   %r11, %r13

    /* ---- layer 7: (3,4) ---- */
    CSWAP   %r11, %r12

    /* ---- store the sorted elements ---- */
    movq    %r8,   0(%rbx)
    movq    %r9,   8(%rbx)
    movq    %r10, 16(%rbx)
    movq    %r11, 24(%rbx)
    movq    %r12, 32(%rbx)
    movq    %r13, 40(%rbx)
    movq    %r14, 48(%rbx)
    movq    %r15, 56(%rbx)

    addq    $64, %rbx           /* advance to next group of 8 longs */
    decq    %rbp
    jnz     .Lgroup

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
