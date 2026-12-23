    /* Compare-exchange: conditionally swap \lo and \hi if \lo > \hi. */
    .macro  CE lo, hi
    movq    \lo, %r11
    cmpq    \hi, \lo
    cmovgq  \hi, \lo
    cmovgq  %r11, \hi
    .endm

    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %rbx
    pushq   %rbp

    /* Convert n to the one-past-the-end pointer: a + n. */
    leaq    (%rsi,%rdi,8), %rdi
    cmpq    %rsi, %rdi
    je      .Lsort8_done

.Lsort8_group:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %rbx
    movq    56(%rsi), %rbp

    CE      %rax, %rcx      /* {0, 1} */
    CE      %rdx, %r8       /* {2, 3} */
    CE      %r9,  %r10      /* {4, 5} */
    CE      %rbx, %rbp      /* {6, 7} */
    CE      %rax, %rdx      /* {0, 2} */
    CE      %rcx, %r8       /* {1, 3} */
    CE      %r9,  %rbx      /* {4, 6} */
    CE      %r10, %rbp      /* {5, 7} */
    CE      %rcx, %rdx      /* {1, 2} */
    CE      %r10, %rbx      /* {5, 6} */
    CE      %rax, %r9       /* {0, 4} */
    CE      %r8,  %rbp      /* {3, 7} */
    CE      %rcx, %r10      /* {1, 5} */
    CE      %rdx, %rbx      /* {2, 6} */
    CE      %rcx, %r9       /* {1, 4} */
    CE      %r8,  %rbx      /* {3, 6} */
    CE      %rdx, %r9       /* {2, 4} */
    CE      %r8,  %r10      /* {3, 5} */
    CE      %r8,  %r9       /* {3, 4} */

    movq    %rax,   0(%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %r8,   24(%rsi)
    movq    %r9,   32(%rsi)
    movq    %r10,  40(%rsi)
    movq    %rbx,  48(%rsi)
    movq    %rbp,  56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      .Lsort8_group

.Lsort8_done:
    popq    %rbp
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
