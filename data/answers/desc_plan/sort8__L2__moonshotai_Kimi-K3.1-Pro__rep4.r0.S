    .text

    .macro CE x, y
    movq    \x, %rbp
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %rbp, \y
    .endm

    .globl sort8
    .type sort8, @function
sort8:
    pushq   %rbp
    pushq   %rbx

    shrq    $3, %rdi                /* number of eight-element groups */
    testq   %rdi, %rdi
    je      .Lsort8_done

.Lsort8_loop:
    movq     0(%rsi), %rax          /* x0 */
    movq     8(%rsi), %rbx          /* x1 */
    movq    16(%rsi), %rcx          /* x2 */
    movq    24(%rsi), %rdx          /* x3 */
    movq    32(%rsi), %r8           /* x4 */
    movq    40(%rsi), %r9           /* x5 */
    movq    48(%rsi), %r10          /* x6 */
    movq    56(%rsi), %r11          /* x7 */

    /* Layer 1 */
    CE      %rax, %rcx              /* (0,2) */
    CE      %rbx, %rdx              /* (1,3) */
    CE      %r8,  %r10              /* (4,6) */
    CE      %r9,  %r11              /* (5,7) */

    /* Layer 2 */
    CE      %rax, %r8               /* (0,4) */
    CE      %rbx, %r9               /* (1,5) */
    CE      %rcx, %r10              /* (2,6) */
    CE      %rdx, %r11              /* (3,7) */

    /* Layer 3 */
    CE      %rax, %rbx              /* (0,1) */
    CE      %rcx, %rdx              /* (2,3) */
    CE      %r8,  %r9               /* (4,5) */
    CE      %r10, %r11              /* (6,7) */

    /* Layer 4 */
    CE      %rcx, %r8               /* (2,4) */
    CE      %rdx, %r9               /* (3,5) */

    /* Layer 5 */
    CE      %rbx, %r8               /* (1,4) */
    CE      %rdx, %r10              /* (3,6) */

    /* Layer 6 */
    CE      %rbx, %rcx              /* (1,2) */
    CE      %rdx, %r8               /* (3,4) */
    CE      %r9,  %r10              /* (5,6) */

    movq    %rax,  0(%rsi)
    movq    %rbx,  8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jne     .Lsort8_loop

.Lsort8_done:
    popq    %rbx
    popq    %rbp
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
