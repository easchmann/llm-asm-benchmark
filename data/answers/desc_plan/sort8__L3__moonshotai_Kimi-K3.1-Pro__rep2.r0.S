    .text

    /* Compare-exchange: \x receives the signed minimum, \y the maximum. */
    .macro CE x, y
    movq    \x, %rax
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %rax, \y
    .endm

    .globl sort8
    .type sort8, @function
sort8:
    /* Defensive guard for out-of-contract small or negative n. */
    cmpq    $8, %rdi
    jl      .Lreturn

    movq    %rdi, %rcx
    shrq    $3, %rcx                /* rcx = floor(n / 8) */

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

.Lgroup_loop:
    movq     0(%rsi), %r8
    movq     8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* 19-comparator sorting network for eight elements. */
    CE      %r8,  %r9               /* (0,1) */
    CE      %r10, %r11              /* (2,3) */
    CE      %r12, %r13              /* (4,5) */
    CE      %r14, %r15              /* (6,7) */

    CE      %r8,  %r10              /* (0,2) */
    CE      %r9,  %r11              /* (1,3) */
    CE      %r12, %r14              /* (4,6) */
    CE      %r13, %r15              /* (5,7) */

    CE      %r9,  %r10              /* (1,2) */
    CE      %r13, %r14              /* (5,6) */
    CE      %r8,  %r12              /* (0,4) */
    CE      %r11, %r15              /* (3,7) */

    CE      %r9,  %r13              /* (1,5) */
    CE      %r10, %r14              /* (2,6) */

    CE      %r9,  %r12              /* (1,4) */
    CE      %r11, %r14              /* (3,6) */

    CE      %r10, %r12              /* (2,4) */
    CE      %r11, %r13              /* (3,5) */

    CE      %r11, %r12              /* (3,4) */

    movq    %r8,   0(%rsi)
    movq    %r9,   8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    decq    %rcx
    jnz     .Lgroup_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Lreturn:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
