/* void sort8(long n, long *a)
 * Sorts each group of 8 consecutive longs in place, ascending.
 * n is a positive multiple of 8.
 *
 * Registers:
 *   rdi = remaining element count
 *   rsi = pointer to current group
 *   rax, rcx, rdx, r8, r9, r10, r11, rbx = the 8 group values
 *   r12 = temporary for compare-exchange
 */

    .text
    .globl sort8
    .type  sort8, @function

/* CE lo, hi : compare-exchange so that lo gets min, hi gets max.
 * Flags come from cmp hi, lo (computes lo - hi); mov does not touch flags. */
    .macro CE lo, hi
        mov   %\lo, %r12
        cmp   %\hi, %\lo
        cmovg %\hi, %\lo
        cmovg %r12, %\hi
    .endm

sort8:
    push  %rbx
    push  %r12

    test  %rdi, %rdi
    jle   .Ldone

.Lloop:
    /* Load the 8 elements of the current group */
    mov    0(%rsi), %rax
    mov    8(%rsi), %rcx
    mov   16(%rsi), %rdx
    mov   24(%rsi), %r8
    mov   32(%rsi), %r9
    mov   40(%rsi), %r10
    mov   48(%rsi), %r11
    mov   56(%rsi), %rbx

    /* Batcher odd-even merge sort network for 8 inputs (19 comparators) */
    /* Sort the two halves of 4 */
    CE    rax, rcx
    CE    rdx, r8
    CE    r9,  r10
    CE    r11, rbx

    CE    rax, rdx
    CE    rcx, r8
    CE    r9,  r11
    CE    r10, rbx

    CE    rcx, rdx
    CE    r10, r11

    /* Merge */
    CE    rax, r9
    CE    rcx, r10
    CE    rdx, r11
    CE    r8,  rbx

    CE    rdx, r9
    CE    r8,  r10

    CE    rcx, rdx
    CE    r8,  r9
    CE    r10, r11

    /* Store the sorted group back */
    mov   %rax,  0(%rsi)
    mov   %rcx,  8(%rsi)
    mov   %rdx, 16(%rsi)
    mov   %r8,  24(%rsi)
    mov   %r9,  32(%rsi)
    mov   %r10, 40(%rsi)
    mov   %r11, 48(%rsi)
    mov   %rbx, 56(%rsi)

    add   $64, %rsi
    sub   $8,  %rdi
    jg    .Lloop

.Ldone:
    pop   %r12
    pop   %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
