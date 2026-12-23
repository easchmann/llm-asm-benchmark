    .text
    .globl sort8

# void sort8(long n, long *a)
# n is a positive multiple of 8, sorts each block of 8 longs in place.
sort8:
    pushq   %rbx
    pushq   %rbp

    # rdi = number of groups = n / 8
    shrq    $3, %rdi
    # rsi points to start of current group

.Lgroup_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load 8 elements into registers:
    # e0=rax, e1=rcx, e2=rdx, e3=r8, e4=r9, e5=r10, e6=r11, e7=rbx
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # NET[0] (0,1)
    movq    %rax, %rbp
    cmpq    %rcx, %rbp
    cmovgq  %rcx, %rax
    cmovgq  %rbp, %rcx

    # NET[1] (2,3)
    movq    %rdx, %rbp
    cmpq    %r8, %rbp
    cmovgq  %r8, %rdx
    cmovgq  %rbp, %r8

    # NET[2] (4,5)
    movq    %r9, %rbp
    cmpq    %r10, %rbp
    cmovgq  %r10, %r9
    cmovgq  %rbp, %r10

    # NET[3] (6,7)
    movq    %r11, %rbp
    cmpq    %rbx, %rbp
    cmovgq  %rbx, %r11
    cmovgq  %rbp, %rbx

    # NET[4] (0,2)
    movq    %rax, %rbp
    cmpq    %rdx, %rbp
    cmovgq  %rdx, %rax
    cmovgq  %rbp, %rdx

    # NET[5] (1,3)
    movq    %rcx, %rbp
    cmpq    %r8, %rbp
    cmovgq  %r8, %rcx
    cmovgq  %rbp, %r8

    # NET[6] (4,6)
    movq    %r9, %rbp
    cmpq    %r11, %rbp
    cmovgq  %r11, %r9
    cmovgq  %rbp, %r11

    # NET[7] (5,7)
    movq    %r10, %rbp
    cmpq    %rbx, %rbp
    cmovgq  %rbx, %r10
    cmovgq  %rbp, %rbx

    # NET[8] (1,2)
    movq    %rcx, %rbp
    cmpq    %rdx, %rbp
    cmovgq  %rdx, %rcx
    cmovgq  %rbp, %rdx

    # NET[9] (5,6)
    movq    %r10, %rbp
    cmpq    %r11, %rbp
    cmovgq  %r11, %r10
    cmovgq  %rbp, %r11

    # NET[10] (0,4)
    movq    %rax, %rbp
    cmpq    %r9, %rbp
    cmovgq  %r9, %rax
    cmovgq  %rbp, %r9

    # NET[11] (3,7)
    movq    %r8, %rbp
    cmpq    %rbx, %rbp
    cmovgq  %rbx, %r8
    cmovgq  %rbp, %rbx

    # NET[12] (1,5)
    movq    %rcx, %rbp
    cmpq    %r10, %rbp
    cmovgq  %r10, %rcx
    cmovgq  %rbp, %r10

    # NET[13] (2,6)
    movq    %rdx, %rbp
    cmpq    %r11, %rbp
    cmovgq  %r11, %rdx
    cmovgq  %rbp, %r11

    # NET[14] (1,4)
    movq    %rcx, %rbp
    cmpq    %r9, %rbp
    cmovgq  %r9, %rcx
    cmovgq  %rbp, %r9

    # NET[15] (3,6)
    movq    %r8, %rbp
    cmpq    %r11, %rbp
    cmovgq  %r11, %r8
    cmovgq  %rbp, %r11

    # NET[16] (2,4)
    movq    %rdx, %rbp
    cmpq    %r9, %rbp
    cmovgq  %r9, %rdx
    cmovgq  %rbp, %r9

    # NET[17] (3,5)
    movq    %r8, %rbp
    cmpq    %r10, %rbp
    cmovgq  %r10, %r8
    cmovgq  %rbp, %r10

    # NET[18] (3,4)
    movq    %r8, %rbp
    cmpq    %r9, %rbp
    cmovgq  %r9, %r8
    cmovgq  %rbp, %r9

    # Store back
    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jmp     .Lgroup_loop

.Ldone:
    popq    %rbp
    popq    %rbx
    ret
