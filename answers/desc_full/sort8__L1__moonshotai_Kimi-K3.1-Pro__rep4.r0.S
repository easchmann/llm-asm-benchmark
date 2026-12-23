    .macro CE x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovgq  \y, \x
    cmovgq  %r12, \y
    .endm

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4
sort8:
    pushq   %rbx
    pushq   %r12

    /* End address: a + n.  n is positive and a multiple of 8. */
    leaq    (%rsi,%rdi,8), %rdi

    .p2align 4
.Lgroup:
    /* Registers hold elements 0 through 7, respectively. */
    movq      0(%rsi), %r8
    movq      8(%rsi), %r9
    movq     16(%rsi), %r10
    movq     24(%rsi), %r11
    movq     32(%rsi), %rax
    movq     40(%rsi), %rcx
    movq     48(%rsi), %rdx
    movq     56(%rsi), %rbx

    /* A 19-comparator sorting network for eight elements. */
    CE      %r8,  %r9       /* (0,1) */
    CE      %r10, %r11      /* (2,3) */
    CE      %rax, %rcx      /* (4,5) */
    CE      %rdx, %rbx      /* (6,7) */

    CE      %r8,  %r10      /* (0,2) */
    CE      %r9,  %r11      /* (1,3) */
    CE      %rax, %rdx      /* (4,6) */
    CE      %rcx, %rbx      /* (5,7) */

    CE      %r9,  %r10      /* (1,2) */
    CE      %rcx, %rdx      /* (5,6) */
    CE      %r8,  %rax      /* (0,4) */
    CE      %r11, %rbx      /* (3,7) */

    CE      %r9,  %rcx      /* (1,5) */
    CE      %r10, %rdx      /* (2,6) */

    CE      %r9,  %rax      /* (1,4) */
    CE      %r11, %rdx      /* (3,6) */

    CE      %r10, %rax      /* (2,4) */
    CE      %r11, %rcx      /* (3,5) */

    CE      %r11, %rax      /* (3,4) */

    movq    %r8,    0(%rsi)
    movq    %r9,    8(%rsi)
    movq    %r10,  16(%rsi)
    movq    %r11,  24(%rsi)
    movq    %rax,  32(%rsi)
    movq    %rcx,  40(%rsi)
    movq    %rdx,  48(%rsi)
    movq    %rbx,  56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lgroup

    popq    %r12
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
