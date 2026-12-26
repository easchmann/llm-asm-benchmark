/* sort8(long n, long *a)
 *
 * Sorts each consecutive block of 8 signed 64-bit values in place,
 * ascending.  Uses the optimal 19-comparator sorting network for
 * 8 elements (depth 6):
 *
 *   layer 1: (0,1) (2,3) (4,5) (6,7)
 *   layer 2: (0,2) (1,3) (4,6) (5,7)
 *   layer 3: (1,2) (5,6)
 *   layer 4: (0,4) (1,5) (2,6) (3,7)
 *   layer 5: (2,4) (3,5)
 *   layer 6: (1,2) (3,4) (5,6)
 *
 * Every compare-exchange is branch-free (cmpq + two cmovg).
 *
 * System V AMD64 ABI:  rdi = n, rsi = a
 */

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function

/* compare-exchange: lo = min(lo, hi), hi = max(lo, hi); signed */
.macro CE lo, hi
    movq  \lo, %rax
    cmpq  \hi, \lo
    cmovg \hi, \lo
    cmovg %rax, \hi
.endm

sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rcx
    shrq  $3, %rcx              /* rcx = n / 8 = number of blocks (>= 1) */

.Lsort8_block:
    /* load the block */
    movq   0(%rsi), %r8
    movq   8(%rsi), %r9
    movq  16(%rsi), %r10
    movq  24(%rsi), %r11
    movq  32(%rsi), %r12
    movq  40(%rsi), %r13
    movq  48(%rsi), %r14
    movq  56(%rsi), %r15

    /* layer 1: sort pairs */
    CE %r8,  %r9
    CE %r10, %r11
    CE %r12, %r13
    CE %r14, %r15

    /* layer 2: merge pairs into sorted quadruples */
    CE %r8,  %r10
    CE %r9,  %r11
    CE %r12, %r14
    CE %r13, %r15

    /* layer 3 */
    CE %r9,  %r10
    CE %r13, %r14

    /* layer 4: merge the two sorted quadruples */
    CE %r8,  %r12
    CE %r9,  %r13
    CE %r10, %r14
    CE %r11, %r15

    /* layer 5 */
    CE %r10, %r12
    CE %r11, %r13

    /* layer 6 */
    CE %r9,  %r10
    CE %r11, %r12
    CE %r13, %r14

    /* store the block */
    movq  %r8,   0(%rsi)
    movq  %r9,   8(%rsi)
    movq  %r10, 16(%rsi)
    movq  %r11, 24(%rsi)
    movq  %r12, 32(%rsi)
    movq  %r13, 40(%rsi)
    movq  %r14, 48(%rsi)
    movq  %r15, 56(%rsi)

    addq  $64, %rsi
    decq  %rcx
    jne   .Lsort8_block

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
