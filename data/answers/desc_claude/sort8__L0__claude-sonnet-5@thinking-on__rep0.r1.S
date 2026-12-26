.globl sort8
.text
.type sort8,@function
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rcx          /* rcx = current group pointer */
    leaq    (%rsi,%rdi,8), %rdx /* rdx = end pointer (a + n*8 bytes) */

.Lloop:
    cmpq    %rdx, %rcx
    jae     .Ldone

    movq    0(%rcx),  %r8
    movq    8(%rcx),  %r9
    movq    16(%rcx), %r10
    movq    24(%rcx), %r11
    movq    32(%rcx), %r12
    movq    40(%rcx), %r13
    movq    48(%rcx), %r14
    movq    56(%rcx), %r15

    /* (0,1) */
    cmpq    %r9, %r8
    movq    %r8, %rax
    cmovg   %r9, %r8
    cmovg   %rax, %r9

    /* (2,3) */
    cmpq    %r11, %r10
    movq    %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    /* (4,5) */
    cmpq    %r13, %r12
    movq    %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    /* (6,7) */
    cmpq    %r15, %r14
    movq    %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    /* (0,2) */
    cmpq    %r10, %r8
    movq    %r8, %rax
    cmovg   %r10, %r8
    cmovg   %rax, %r10

    /* (1,3) */
    cmpq    %r11, %r9
    movq    %r9, %rax
    cmovg   %r11, %r9
    cmovg   %rax, %r11

    /* (4,6) */
    cmpq    %r14, %r12
    movq    %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    /* (5,7) */
    cmpq    %r15, %r13
    movq    %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    /* (1,2) */
    cmpq    %r10, %r9
    movq    %r9, %rax
    cmovg   %r10, %r9
    cmovg   %rax, %r10

    /* (5,6) */
    cmpq    %r14, %r13
    movq    %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    /* (0,4) */
    cmpq    %r12, %r8
    movq    %r8, %rax
    cmovg   %r12, %r8
    cmovg   %rax, %r12

    /* (3,7) */
    cmpq    %r15, %r11
    movq    %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    /* (1,5) */
    cmpq    %r13, %r9
    movq    %r9, %rax
    cmovg   %r13, %r9
    cmovg   %rax, %r13

    /* (2,6) */
    cmpq    %r14, %r10
    movq    %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    /* (1,4) */
    cmpq    %r12, %r9
    movq    %r9, %rax
    cmovg   %r12, %r9
    cmovg   %rax, %r12

    /* (3,6) */
    cmpq    %r14, %r11
    movq    %r11, %rax
    cmovg   %r14, %r11
    cmovg   %rax, %r14

    /* (2,4) */
    cmpq    %r12, %r10
    movq    %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    /* (3,5) */
    cmpq    %r13, %r11
    movq    %r11, %rax
    cmovg   %r13, %r11
    cmovg   %rax, %r13

    /* (3,4) */
    cmpq    %r12, %r11
    movq    %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    movq    %r8,  0(%rcx)
    movq    %r9,  8(%rcx)
    movq    %r10, 16(%rcx)
    movq    %r11, 24(%rcx)
    movq    %r12, 32(%rcx)
    movq    %r13, 40(%rcx)
    movq    %r14, 48(%rcx)
    movq    %r15, 56(%rcx)

    addq    $64, %rcx
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
