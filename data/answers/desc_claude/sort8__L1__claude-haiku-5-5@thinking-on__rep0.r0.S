/* sort8: sort each group of 8 signed 64-bit longs in place.
 *   void sort8(long n, long *a);   n is a positive multiple of 8
 *
 * Each group is loaded into 8 registers and sorted with a fixed
 * 19-comparator, 6-layer sorting network. Each compare-exchange is
 * branch-free (mov/cmp/cmov), so the work does not depend on the data.
 */

    .text

/* CE lo, hi : after this, lo <= hi (signed). Uses %rax as the only temp.
 * Flags from cmp survive the cmovs, since cmov does not modify flags. */
    .macro CE lo, hi
    mov     %\lo, %rax
    cmp     %\hi, %rax          /* flags from rax - hi: greater <=> lo > hi */
    cmovg   %\hi, %\lo          /* if lo > hi: lo = hi (minimum) */
    cmovg   %rax, %\hi          /* if lo > hi: hi = old lo (maximum) */
    .endm

    .globl sort8
    .type  sort8, @function
sort8:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rdx
    shr     $3, %rdx            /* rdx = number of groups = n / 8 */
    test    %rdx, %rdx
    jz      .Ldone

.Lgroup:
    mov     0(%rsi),  %rbx
    mov     8(%rsi),  %rbp
    mov     16(%rsi), %r12
    mov     24(%rsi), %r13
    mov     32(%rsi), %r14
    mov     40(%rsi), %r15
    mov     48(%rsi), %r8
    mov     56(%rsi), %r9

    /* Sorting network, 6 layers, 19 comparators.
     * Register mapping: v0=rbx v1=rbp v2=r12 v3=r13 v4=r14 v5=r15 v6=r8 v7=r9 */

    /* Layer 1 */
    CE rbx, r12
    CE rbp, r13
    CE r14, r8
    CE r15, r9

    /* Layer 2 */
    CE rbx, r14
    CE rbp, r15
    CE r12, r8
    CE r13, r9

    /* Layer 3 */
    CE rbx, rbp
    CE r12, r13
    CE r14, r15
    CE r8,  r9

    /* Layer 4 */
    CE r12, r14
    CE r13, r15

    /* Layer 5 */
    CE rbp, r14
    CE r13, r8

    /* Layer 6 */
    CE rbp, r12
    CE r13, r14
    CE r15, r8

    mov     %rbx, 0(%rsi)
    mov     %rbp, 8(%rsi)
    mov     %r12, 16(%rsi)
    mov     %r13, 24(%rsi)
    mov     %r14, 32(%rsi)
    mov     %r15, 40(%rsi)
    mov     %r8,  48(%rsi)
    mov     %r9,  56(%rsi)

    add     $64, %rsi
    dec     %rdx
    jnz     .Lgroup

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
