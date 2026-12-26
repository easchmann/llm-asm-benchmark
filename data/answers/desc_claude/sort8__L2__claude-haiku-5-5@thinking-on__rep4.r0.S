/* void sort8(long n, long *a);
 * Sorts each consecutive group of 8 longs in place.
 * Uses Batcher's 19-comparator odd-even merge network on scalar registers.
 * Each compare-exchange is branch-free: cmp + two cmov.
 *
 * Register map (wires 0..7):
 *   0=rax 1=rcx 2=rdx 3=r8 4=r9 5=r10 6=rsi 7=rdi
 * Temp: r11. Group pointer: r12. End pointer: r13 (both callee-saved).
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* CE x, y : x = min(x,y), y = max(x,y) (signed) */
    .macro CE x, y
    movq    %\x, %r11
    cmpq    %\y, %\x          /* flags from x - y */
    cmovgq  %\y, %\x          /* if x > y: x = y  (min) */
    cmovgq  %r11, %\y         /* if x > y: y = old x (max) */
    .endm

sort8:
    pushq   %r12
    pushq   %r13
    leaq    (%rsi,%rdi,8), %r13   /* end = a + n */
    movq    %rsi, %r12            /* p = a */

.Lloop:
    cmpq    %r13, %r12
    jae     .Ldone

    movq    0(%r12),  %rax
    movq    8(%r12),  %rcx
    movq    16(%r12), %rdx
    movq    24(%r12), %r8
    movq    32(%r12), %r9
    movq    40(%r12), %r10
    movq    48(%r12), %rsi
    movq    56(%r12), %rdi

    /* Batcher odd-even merge sort, 8 inputs, 19 comparators, depth 6 */
    CE      rax, rcx
    CE      rdx, r8
    CE      r9,  r10
    CE      rsi, rdi

    CE      rax, rdx
    CE      rcx, r8
    CE      r9,  rsi
    CE      r10, rdi

    CE      rcx, rdx
    CE      r10, rsi

    CE      rax, r9
    CE      rcx, r10
    CE      rdx, rsi
    CE      r8,  rdi

    CE      rdx, r9
    CE      r8,  r10

    CE      rcx, rdx
    CE      r8,  r9
    CE      r10, rsi

    movq    %rax, 0(%r12)
    movq    %rcx, 8(%r12)
    movq    %rdx, 16(%r12)
    movq    %r8,  24(%r12)
    movq    %r9,  32(%r12)
    movq    %r10, 40(%r12)
    movq    %rsi, 48(%r12)
    movq    %rdi, 56(%r12)

    addq    $64, %r12
    jmp     .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
