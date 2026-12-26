    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a);
# System V:  n in %rdi,  a in %rsi
#
# Registers:
#   %rdi (loop end ptr), %rsi (data ptr), %rbx (callee-saved, bound)
#   %rax, %rcx, %rdx  scratch for comparator (lo, tmp, hi)
#   %r8-%r15          8-live data for one group of 8 elements
#
# Network nodes (indices into r8=x0 ... r15=x7)

sort8:
    pushq   %rbx
    testq   %rdi, %rdi
    jle     .Lend

    leaq   (%rsi, %rdi, 8), %rbx      /* rbx = end pointer */

.Lloop:
    /* load 8 longs */
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* --- CMP-list from NET[19][2] --- */

    /* (0,1) */
    movq    %r8,  %rax
    movq    %r9,  %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r8
    movq    %rdx, %r9

    /* (2,3) */
    movq    %r10, %rax
    movq    %r11, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r10
    movq    %rdx, %r11

    /* (4,5) */
    movq    %r12, %rax
    movq    %r13, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r12
    movq    %rdx, %r13

    /* (6,7) */
    movq    %r14, %rax
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r14
    movq    %rdx, %r15

    /* (0,2) */
    movq    %r8,  %rax
    movq    %r10, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r8
    movq    %rdx, %r10

    /* (1,3) */
    movq    %r9,  %rax
    movq    %r11, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r9
    movq    %rdx, %r11

    /* (4,6) */
    movq    %r12, %rax
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r12
    movq    %rdx, %r14

    /* (5,7) */
    movq    %r13, %rax
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r13
    movq    %rdx, %r15

    /* (1,2) */
    movq    %r9,  %rax
    movq    %r10, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r9
    movq    %rdx, %r10

    /* (5,6) */
    movq    %r13, %rax
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r13
    movq    %rdx, %r14

    /* (0,4) */
    movq    %r8,  %rax
    movq    %r12, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r8
    movq    %rdx, %r12

    /* (3,7) */
    movq    %r11, %rax
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r11
    movq    %rdx, %r15

    /* (1,5) */
    movq    %r9,  %rax
    movq    %r13, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r9
    movq    %rdx, %r13

    /* (2,6) */
    movq    %r10, %rax
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r10
    movq    %rdx, %r14

    /* (1,4) */
    movq    %r9,  %rax
    movq    %r12, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r9
    movq    %rdx, %r12

    /* (3,6) */
    movq    %r11, %rax
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r11
    movq    %rdx, %r14

    /* (2,4) */
    movq    %r10, %rax
    movq    %r12, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r10
    movq    %rdx, %r12

    /* (3,5) */
    movq    %r11, %rax
    movq    %r13, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r11
    movq    %rdx, %r13

    /* (3,4) */
    movq    %r11, %rax
    movq    %r12, %rdx
    cmpq    %rax, %rdx
    movq    %rax, %rcx
    cmovl   %rdx, %rax
    cmovl   %rcx, %rdx
    movq    %rax, %r11
    movq    %rdx, %r12

    /* store 8 longs */
    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rbx, %rsi
    jb      .Lloop

.Lend:
    popq    %rbx
    ret

    .size sort8, .-sort8
