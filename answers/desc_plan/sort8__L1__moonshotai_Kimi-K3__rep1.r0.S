/* sort8.S — void sort8(long n, long *a)
 *
 * %rdi = n   (positive multiple of 8)
 * %rsi = a   (base pointer, 8-byte elements)
 *
 * For each group of 8 consecutive elements, sorts the group ascending
 * (signed 64-bit), in place.  Each group is loaded into %r8..%r15 and
 * ordered with a fixed branchless sorting network of 19 compare-exchanges
 * (optimal comparator count for 8 inputs, depth 6).  No calls, no SIMD.
 *
 * System V AMD64 ABI.  GNU assembler, AT&T syntax.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* CE A, B: compare-exchange — leaves min(A,B) in A, max(A,B) in B.
 * Signed 64-bit ordering via cmpq/cmovgq.  The old value of A is saved
 * in %rax first; both cmovs read the flags of the single cmpq.
 */
.macro CE A, B
    movq    \A, %rax
    cmpq    \B, \A          /* flags := A - B (signed) */
    cmovgq  \B, \A          /* if A > B: A = B      -> A = min */
    cmovgq  %rax, \B        /* if A > B: B = old A  -> B = max */
.endm

sort8:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx
    shrq    $3, %rcx            /* rcx = n / 8 = group count */
    testq   %rcx, %rcx
    jz      .Ldone              /* defensive; contract says n >= 8 */

    .p2align 4
.Lgroup:
    /* load group: x0..x7 -> %r8..%r15 */
    movq    0(%rsi),  %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* sorting network, 19 comparators */
    /* stage 1 */
    CE  %r8,  %r10              /* (0,2) */
    CE  %r9,  %r11              /* (1,3) */
    CE  %r12, %r14              /* (4,6) */
    CE  %r13, %r15              /* (5,7) */
    /* stage 2 */
    CE  %r8,  %r12              /* (0,4) */
    CE  %r9,  %r13              /* (1,5) */
    CE  %r10, %r14              /* (2,6) */
    CE  %r11, %r15              /* (3,7) */
    /* stage 3 */
    CE  %r8,  %r9               /* (0,1) */
    CE  %r10, %r11              /* (2,3) */
    CE  %r12, %r13              /* (4,5) */
    CE  %r14, %r15              /* (6,7) */
    /* stage 4 */
    CE  %r10, %r12              /* (2,4) */
    CE  %r11, %r13              /* (3,5) */
    /* stage 5 */
    CE  %r9,  %r12              /* (1,4) */
    CE  %r11, %r14              /* (3,6) */
    /* stage 6 */
    CE  %r9,  %r10              /* (1,2) */
    CE  %r11, %r12              /* (3,4) */
    CE  %r13, %r14              /* (5,6) */
    /* now %r8 <= %r9 <= ... <= %r15 */

    /* store sorted group */
    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi           /* next group (8 * 8 bytes) */
    decq    %rcx
    jnz     .Lgroup

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size   sort8, .-sort8
