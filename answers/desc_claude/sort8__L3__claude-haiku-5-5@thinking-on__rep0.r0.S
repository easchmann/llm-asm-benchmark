/* sort8: sort each consecutive group of 8 signed 64-bit longs in place.
 *   void sort8(long n, long *a);   // n > 0, n multiple of 8
 * System V AMD64: rdi = n, rsi = a.
 *
 * Each group is loaded into 8 registers, sorted by a 19-comparator
 * network (Batcher odd-even merge sort, depth 6), and stored back.
 * Compare-exchange is branch-free:
 *     x' = min(x,y), y' = max(x,y)
 */

    .text
    .globl sort8
    .type  sort8, @function

/* CE x, y : after this, x = min(x,y) and y = max(x,y)  (signed)
 * Uses %rbp as scratch. Flags from cmp survive the mov. */
    .macro CE x, y
        movq  \x, %rbp          /* rbp = old x          */
        cmpq  \y, \x            /* flags = x - y        */
        cmovg \y, \x            /* if x > y: x = y      */
        cmovg %rbp, \y          /* if x > y: y = old x  */
    .endm

sort8:
    cmpq  $0, %rdi
    jle   .Ldone                /* nothing to do if n <= 0 */

    pushq %rbx
    pushq %rbp

.Lloop:
    /* Load group: d0..d7 = rax, rcx, rdx, r8, r9, r10, r11, rbx */
    movq  0(%rsi),  %rax
    movq  8(%rsi),  %rcx
    movq  16(%rsi), %rdx
    movq  24(%rsi), %r8
    movq  32(%rsi), %r9
    movq  40(%rsi), %r10
    movq  48(%rsi), %r11
    movq  56(%rsi), %rbx

    /* Layer 1 */
    CE %rax, %rcx
    CE %rdx, %r8
    CE %r9,  %r10
    CE %r11, %rbx

    /* Layer 2 */
    CE %rax, %rdx
    CE %rcx, %r8
    CE %r9,  %r11
    CE %r10, %rbx

    /* Layer 3 */
    CE %rcx, %rdx
    CE %r10, %r11

    /* Layer 4 */
    CE %rax, %r9
    CE %rcx, %r10
    CE %rdx, %r11
    CE %r8,  %rbx

    /* Layer 5 */
    CE %rdx, %r9
    CE %r8,  %r10

    /* Layer 6 */
    CE %rcx, %rdx
    CE %r8,  %r9
    CE %r10, %r11

    /* Store group back */
    movq  %rax, 0(%rsi)
    movq  %rcx, 8(%rsi)
    movq  %rdx, 16(%rsi)
    movq  %r8,  24(%rsi)
    movq  %r9,  32(%rsi)
    movq  %r10, 40(%rsi)
    movq  %r11, 48(%rsi)
    movq  %rbx, 56(%rsi)

    addq  $64, %rsi
    subq  $8,  %rdi
    jg    .Lloop

    popq  %rbp
    popq  %rbx

.Ldone:
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
