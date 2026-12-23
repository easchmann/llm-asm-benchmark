    .macro CE lo, hi
    movq    \lo, %rdi
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %rdi, \hi
    .endm

    .text
    .globl sort8
    .type sort8, @function
sort8:
    cmpq    $8, %rdi
    jl      .Lsort8_done

    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %r8
    shrq    $3, %r8

    .p2align 4
.Lsort8_group:
    /* x0 through x7 */
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r9
    movq    32(%rsi), %r10
    movq    40(%rsi), %r11
    movq    48(%rsi), %rbx
    movq    56(%rsi), %rbp

    /* Sort two groups of four. */
    CE      %rax, %rcx       /* (0,1) */
    CE      %rdx, %r9        /* (2,3) */
    CE      %r10, %r11       /* (4,5) */
    CE      %rbx, %rbp       /* (6,7) */

    CE      %rax, %rdx       /* (0,2) */
    CE      %rcx, %r9        /* (1,3) */
    CE      %r10, %rbx       /* (4,6) */
    CE      %r11, %rbp       /* (5,7) */

    CE      %rcx, %rdx       /* (1,2) */
    CE      %r11, %rbx       /* (5,6) */

    /* Merge the two sorted groups. */
    CE      %rax, %r10       /* (0,4) */
    CE      %rcx, %r11       /* (1,5) */
    CE      %rdx, %rbx       /* (2,6) */
    CE      %r9, %rbp        /* (3,7) */

    CE      %rdx, %r10       /* (2,4) */
    CE      %r9, %r11        /* (3,5) */

    CE      %rcx, %rdx       /* (1,2) */
    CE      %r9, %r10        /* (3,4) */
    CE      %r11, %rbx       /* (5,6) */

    movq    %rax,   0(%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %r9,   24(%rsi)
    movq    %r10,  32(%rsi)
    movq    %r11,  40(%rsi)
    movq    %rbx,  48(%rsi)
    movq    %rbp,  56(%rsi)

    addq    $64, %rsi
    decq    %r8
    jnz     .Lsort8_group

    popq    %rbp
    popq    %rbx
.Lsort8_done:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
