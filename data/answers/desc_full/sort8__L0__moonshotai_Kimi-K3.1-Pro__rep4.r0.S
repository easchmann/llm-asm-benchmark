        .text
        .globl sort8
        .type sort8, @function

        /* Compare and conditionally swap two signed 64-bit registers.
           %rbp holds the original value of the first operand. */
        .macro compare_swap lo, hi
        movq    \lo, %rbp
        cmpq    \hi, \lo
        cmovg   \hi, \lo
        cmovg   %rbp, \hi
        .endm

sort8:
        pushq   %rbp
        pushq   %rbx

        /* %rbx = one-past-the-end pointer; %rsi = current group. */
        leaq    (%rsi,%rdi,8), %rbx

.Lsort8_loop:
        movq     0(%rsi), %rax       /* v[0] */
        movq     8(%rsi), %rcx       /* v[1] */
        movq    16(%rsi), %rdx       /* v[2] */
        movq    24(%rsi), %r8        /* v[3] */
        movq    32(%rsi), %r9        /* v[4] */
        movq    40(%rsi), %r10       /* v[5] */
        movq    48(%rsi), %r11       /* v[6] */
        movq    56(%rsi), %rdi       /* v[7] */

        compare_swap %rax, %rcx      /* 0, 1 */
        compare_swap %rdx, %r8       /* 2, 3 */
        compare_swap %r9,  %r10      /* 4, 5 */
        compare_swap %r11, %rdi      /* 6, 7 */
        compare_swap %rax, %rdx      /* 0, 2 */
        compare_swap %rcx, %r8       /* 1, 3 */
        compare_swap %r9,  %r11      /* 4, 6 */
        compare_swap %r10, %rdi      /* 5, 7 */
        compare_swap %rcx, %rdx      /* 1, 2 */
        compare_swap %r10, %r11      /* 5, 6 */
        compare_swap %rax, %r9       /* 0, 4 */
        compare_swap %r8,  %rdi      /* 3, 7 */
        compare_swap %rcx, %r10      /* 1, 5 */
        compare_swap %rdx, %r11      /* 2, 6 */
        compare_swap %rcx, %r9       /* 1, 4 */
        compare_swap %r8,  %r11      /* 3, 6 */
        compare_swap %rdx, %r9       /* 2, 4 */
        compare_swap %r8,  %r10      /* 3, 5 */
        compare_swap %r8,  %r9       /* 3, 4 */

        movq    %rax,  0(%rsi)
        movq    %rcx,  8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %r8,  24(%rsi)
        movq    %r9,  32(%rsi)
        movq    %r10, 40(%rsi)
        movq    %r11, 48(%rsi)
        movq    %rdi, 56(%rsi)

        addq    $64, %rsi
        cmpq    %rbx, %rsi
        jne     .Lsort8_loop

        popq    %rbx
        popq    %rbp
        ret

        .purgem compare_swap
        .size sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
