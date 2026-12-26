    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a);
# System V: n in %rdi, a in %rsi
#
# Uses only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-%r11
# Saves only %rbx (used as loop end pointer) and reserves 64 bytes of
# stack for the 8 data elements of one group.

sort8:
    pushq   %rbx
    subq    $64, %rsp
    testq   %rdi, %rdi
    jle     .Lend

    leaq    (%rsi, %rdi, 8), %rbx      /* rbx = end pointer */

.Lloop:
    /* load 8 longs */
    movq    0(%rsi), %rax
    movq    %rax, 0(%rsp)
    movq    8(%rsi), %rax
    movq    %rax, 8(%rsp)
    movq    16(%rsi), %rax
    movq    %rax, 16(%rsp)
    movq    24(%rsi), %rax
    movq    %rax, 24(%rsp)
    movq    32(%rsi), %rax
    movq    %rax, 32(%rsp)
    movq    40(%rsi), %rax
    movq    %rax, 40(%rsp)
    movq    48(%rsi), %rax
    movq    %rax, 48(%rsp)
    movq    56(%rsi), %rax
    movq    %rax, 56(%rsp)

    /* --- CMP-list from NET[19][2] --- */

    /* (0,1) */
    movq    0(%rsp), %rax
    movq    8(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 0(%rsp)
    movq    %rdx, 8(%rsp)

    /* (2,3) */
    movq    16(%rsp), %rax
    movq    24(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 16(%rsp)
    movq    %rdx, 24(%rsp)

    /* (4,5) */
    movq    32(%rsp), %rax
    movq    40(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 32(%rsp)
    movq    %rdx, 40(%rsp)

    /* (6,7) */
    movq    48(%rsp), %rax
    movq    56(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 48(%rsp)
    movq    %rdx, 56(%rsp)

    /* (0,2) */
    movq    0(%rsp), %rax
    movq    16(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 0(%rsp)
    movq    %rdx, 16(%rsp)

    /* (1,3) */
    movq    8(%rsp), %rax
    movq    24(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 8(%rsp)
    movq    %rdx, 24(%rsp)

    /* (4,6) */
    movq    32(%rsp), %rax
    movq    48(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 32(%rsp)
    movq    %rdx, 48(%rsp)

    /* (5,7) */
    movq    40(%rsp), %rax
    movq    56(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 40(%rsp)
    movq    %rdx, 56(%rsp)

    /* (1,2) */
    movq    8(%rsp), %rax
    movq    16(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 8(%rsp)
    movq    %rdx, 16(%rsp)

    /* (5,6) */
    movq    40(%rsp), %rax
    movq    48(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 40(%rsp)
    movq    %rdx, 48(%rsp)

    /* (0,4) */
    movq    0(%rsp), %rax
    movq    32(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 0(%rsp)
    movq    %rdx, 32(%rsp)

    /* (3,7) */
    movq    24(%rsp), %rax
    movq    56(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 24(%rsp)
    movq    %rdx, 56(%rsp)

    /* (1,5) */
    movq    8(%rsp), %rax
    movq    40(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 8(%rsp)
    movq    %rdx, 40(%rsp)

    /* (2,6) */
    movq    16(%rsp), %rax
    movq    48(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 16(%rsp)
    movq    %rdx, 48(%rsp)

    /* (1,4) */
    movq    8(%rsp), %rax
    movq    32(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 8(%rsp)
    movq    %rdx, 32(%rsp)

    /* (3,6) */
    movq    24(%rsp), %rax
    movq    48(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 24(%rsp)
    movq    %rdx, 48(%rsp)

    /* (2,4) */
    movq    16(%rsp), %rax
    movq    32(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 16(%rsp)
    movq    %rdx, 32(%rsp)

    /* (3,5) */
    movq    24(%rsp), %rax
    movq    40(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 24(%rsp)
    movq    %rdx, 40(%rsp)

    /* (3,4) */
    movq    24(%rsp), %rax
    movq    32(%rsp), %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, 24(%rsp)
    movq    %rdx, 32(%rsp)

    /* store 8 longs */
    movq    0(%rsp), %rax
    movq    %rax, 0(%rsi)
    movq    8(%rsp), %rax
    movq    %rax, 8(%rsi)
    movq    16(%rsp), %rax
    movq    %rax, 16(%rsi)
    movq    24(%rsp), %rax
    movq    %rax, 24(%rsi)
    movq    32(%rsp), %rax
    movq    %rax, 32(%rsi)
    movq    40(%rsp), %rax
    movq    %rax, 40(%rsi)
    movq    48(%rsp), %rax
    movq    %rax, 48(%rsi)
    movq    56(%rsp), %rax
    movq    %rax, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rbx, %rsi
    jb      .Lloop

.Lend:
    addq    $64, %rsp
    popq    %rbx
    ret

    .size sort8, .-sort8
