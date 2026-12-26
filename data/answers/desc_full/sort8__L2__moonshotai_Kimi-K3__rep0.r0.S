    .file   "sort8.S"

    .text
    .p2align 4

    /* Compare-exchange: makes \x = min(\x,\y), \y = max(\x,\y). */
    .macro SORT_PAIR x, y
        movq    \x, %rbp
        cmpq    \y, \x
        cmovgq  \y, \x
        cmovgq  %rbp, \y
    .endm

    .globl  sort8
    .type   sort8, @function

sort8:
    testq   %rdi, %rdi
    jle     .Lreturn

    pushq   %rbx
    pushq   %rbp

.Lprocess_block:
    movq    (%rsi), %rax        /* a0 */
    movq    8(%rsi), %rcx       /* a1 */
    movq    16(%rsi), %rdx      /* a2 */
    movq    24(%rsi), %r8       /* a3 */
    movq    32(%rsi), %r9       /* a4 */
    movq    40(%rsi), %r10      /* a5 */
    movq    48(%rsi), %r11      /* a6 */
    movq    56(%rsi), %rbx      /* a7 */

    /* Optimal 19-comparator sorting network for 8 elements. */
    SORT_PAIR %rax, %rcx
    SORT_PAIR %rdx, %r8
    SORT_PAIR %r9,  %r10
    SORT_PAIR %r11, %rbx

    SORT_PAIR %rax, %rdx
    SORT_PAIR %rcx, %r8
    SORT_PAIR %r9,  %r11
    SORT_PAIR %r10, %rbx

    SORT_PAIR %rcx, %rdx
    SORT_PAIR %r10, %r11

    SORT_PAIR %rax, %r9
    SORT_PAIR %rcx, %r10
    SORT_PAIR %rdx, %r11
    SORT_PAIR %r8,  %rbx

    SORT_PAIR %rdx, %r9
    SORT_PAIR %r8,  %r10

    SORT_PAIR %rcx, %rdx
    SORT_PAIR %r8,  %r9
    SORT_PAIR %r10, %r11

    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jne     .Lprocess_block

    popq    %rbp
    popq    %rbx

.Lreturn:
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
