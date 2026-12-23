/* sort8: sort each consecutive group of 8 longs in place.
 *
 * void sort8(long n, long *a);   n is a positive multiple of 8.
 *
 * Each group is loaded into 8 registers, sorted with a fixed
 * 19-comparator sorting network (Batcher odd-even merge sort, depth 6),
 * and stored back. Each compare-exchange is branch-free (cmov).
 *
 * Register use:
 *   rdi = remaining element count, rsi = current group pointer
 *   rax,rbx,rcx,rdx,r8,r9,r10,r11 = the 8 values
 *   r12 = scratch (rbx and r12 are callee-saved, so they are pushed)
 */

    .text
    .globl sort8
    .type  sort8, @function

/* CE lo, hi : afterwards lo = min(lo, hi), hi = max(lo, hi) */
    .macro CE lo, hi
        mov     \lo, %r12
        cmp     \hi, \lo          /* flags = lo - hi               */
        cmovg   \hi, \lo          /* if lo > hi: lo = hi (min)     */
        cmovg   %r12, \hi         /* if lo > hi: hi = old lo (max) */
    .endm

sort8:
    push    %rbx
    push    %r12

    cmp     $0, %rdi
    jle     .Ldone

.Lloop:
    mov     0(%rsi),  %rax
    mov     8(%rsi),  %rbx
    mov     16(%rsi), %rcx
    mov     24(%rsi), %rdx
    mov     32(%rsi), %r8
    mov     40(%rsi), %r9
    mov     48(%rsi), %r10
    mov     56(%rsi), %r11

    /* layer 1 */
    CE      %rax, %rbx
    CE      %rcx, %rdx
    CE      %r8,  %r9
    CE      %r10, %r11

    /* layer 2 */
    CE      %rax, %rcx
    CE      %rbx, %rdx
    CE      %r8,  %r10
    CE      %r9,  %r11

    /* layer 3 */
    CE      %rbx, %rcx
    CE      %r9,  %r10

    /* layer 4 */
    CE      %rax, %r8
    CE      %rbx, %r9
    CE      %rcx, %r10
    CE      %rdx, %r11

    /* layer 5 */
    CE      %rcx, %r8
    CE      %rdx, %r9

    /* layer 6 */
    CE      %rbx, %rcx
    CE      %rdx, %r8
    CE      %r9,  %r10

    mov     %rax, 0(%rsi)
    mov     %rbx, 8(%rsi)
    mov     %rcx, 16(%rsi)
    mov     %rdx, 24(%rsi)
    mov     %r8,  32(%rsi)
    mov     %r9,  40(%rsi)
    mov     %r10, 48(%rsi)
    mov     %r11, 56(%rsi)

    add     $64, %rsi
    sub     $8,  %rdi
    jg      .Lloop

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
