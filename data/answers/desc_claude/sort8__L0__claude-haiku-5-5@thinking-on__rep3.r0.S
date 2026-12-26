/* sort8: sorts each group of 8 consecutive longs in place using a
 * 19-comparator sorting network. Branchless compare-exchange via cmov.
 *
 * void sort8(long n, long *a);   // n is a positive multiple of 8
 *
 * Register use:
 *   rdi = remaining element count (decremented by 8 per group)
 *   rsi = pointer to current group
 *   rax,rbx,rcx,rdx,r8,r9,r10,r11 = the 8 group values v0..v7
 *   r12 = temporary for compare-exchange
 */

    .text
    .globl sort8
    .type  sort8, @function

sort8:
    push    %rbx
    push    %r12

    test    %rdi, %rdi
    jle     .Ldone

.Lgroup:
    mov     (%rsi),  %rax
    mov     8(%rsi), %rbx
    mov     16(%rsi), %rcx
    mov     24(%rsi), %rdx
    mov     32(%rsi), %r8
    mov     40(%rsi), %r9
    mov     48(%rsi), %r10
    mov     56(%rsi), %r11

    /* Layer 1: (0,1) (2,3) (4,5) (6,7) */
    mov     %rax, %r12
    cmp     %rbx, %rax
    cmovg   %rbx, %rax
    cmovg   %r12, %rbx

    mov     %rcx, %r12
    cmp     %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx

    mov     %r8, %r12
    cmp     %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    mov     %r10, %r12
    cmp     %r11, %r10
    cmovg   %r11, %r10
    cmovg   %r12, %r11

    /* Layer 2: (0,2) (1,3) (4,6) (5,7) */
    mov     %rax, %r12
    cmp     %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx

    mov     %rbx, %r12
    cmp     %rdx, %rbx
    cmovg   %rdx, %rbx
    cmovg   %r12, %rdx

    mov     %r8, %r12
    cmp     %r10, %r8
    cmovg   %r10, %r8
    cmovg   %r12, %r10

    mov     %r9, %r12
    cmp     %r11, %r9
    cmovg   %r11, %r9
    cmovg   %r12, %r11

    /* Layer 3: (1,2) (5,6) */
    mov     %rbx, %r12
    cmp     %rcx, %rbx
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx

    mov     %r9, %r12
    cmp     %r10, %r9
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    /* Layer 4: (0,4) (3,7) (1,5) (2,6) */
    mov     %rax, %r12
    cmp     %r8, %rax
    cmovg   %r8, %rax
    cmovg   %r12, %r8

    mov     %rdx, %r12
    cmp     %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %r12, %r11

    mov     %rbx, %r12
    cmp     %r9, %rbx
    cmovg   %r9, %rbx
    cmovg   %r12, %r9

    mov     %rcx, %r12
    cmp     %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %r12, %r10

    /* Layer 5: (1,4) (3,6) (2,4) (3,5) */
    mov     %rbx, %r12
    cmp     %r8, %rbx
    cmovg   %r8, %rbx
    cmovg   %r12, %r8

    mov     %rdx, %r12
    cmp     %r10, %rdx
    cmovg   %r10, %rdx
    cmovg   %r12, %r10

    mov     %rcx, %r12
    cmp     %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %r12, %r8

    mov     %rdx, %r12
    cmp     %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %r12, %r9

    /* Layer 6: (3,4) */
    mov     %rdx, %r12
    cmp     %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %r12, %r8

    /* Store back */
    mov     %rax, (%rsi)
    mov     %rbx, 8(%rsi)
    mov     %rcx, 16(%rsi)
    mov     %rdx, 24(%rsi)
    mov     %r8,  32(%rsi)
    mov     %r9,  40(%rsi)
    mov     %r10, 48(%rsi)
    mov     %r11, 56(%rsi)

    add     $64, %rsi
    sub     $8, %rdi
    jg      .Lgroup

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
