    .text
    .globl sort8
    .type sort8, @function

sort8:
    // rdi = n (multiple of 8)
    // rsi = a

    // Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    shrq    $3, %rdi            // rdi = n/8 groups
    xorl    %ecx, %ecx          // group counter = 0

.Lgroup_loop:
    // Load 8 longs into registers
    movq    (%rsi,%rcx,8), %rax
    movq    8(%rsi,%rcx,8), %rbx
    movq    16(%rsi,%rcx,8), %rdx
    movq    24(%rsi,%rcx,8), %r8
    movq    32(%rsi,%rcx,8), %r9
    movq    40(%rsi,%rcx,8), %r10
    movq    48(%rsi,%rcx,8), %r11
    movq    56(%rsi,%rcx,8), %r12

    // Sorting network for 8 elements 
    // This network is a known optimal sorting network for 8 inputs.

    // 1) Compare (0,7), (1,6), (2,5), (3,4)
    cmpq    %r12, %rax
    jle     .Lskip1a
    xchgq   %rax, %r12
.Lskip1a:
    cmpq    %r11, %rbx
    jle     .Lskip1b
    xchgq   %rbx, %r11
.Lskip1b:
    cmpq    %r10, %rdx
    jle     .Lskip1c
    xchgq   %rdx, %r10
.Lskip1c:
    cmpq    %r9, %r8
    jle     .Lskip1d
    xchgq   %r8, %r9
.Lskip1d:

    // 2) Compare (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdx, %rax
    jle     .Lskip2a
    xchgq   %rax, %rdx
.Lskip2a:
    cmpq    %r8, %rbx
    jle     .Lskip2b
    xchgq   %rbx, %r8
.Lskip2b:
    cmpq    %r10, %r9
    jle     .Lskip2c
    xchgq   %r9, %r10
.Lskip2c:
    cmpq    %r12, %r11
    jle     .Lskip2d
    xchgq   %r11, %r12
.Lskip2d:

    // 3) Compare (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     .Lskip3a
    xchgq   %rax, %rbx
.Lskip3a:
    cmpq    %r8, %rdx
    jle     .Lskip3b
    xchgq   %rdx, %r8
.Lskip3b:
    cmpq    %r10, %r9
    jle     .Lskip3c
    xchgq   %r9, %r10
.Lskip3c:
    cmpq    %r12, %r11
    jle     .Lskip3d
    xchgq   %r11, %r12
.Lskip3d:

    // 4) Compare (1,2), (5,6)
    cmpq    %rdx, %rbx
    jle     .Lskip4a
    xchgq   %rbx, %rdx
.Lskip4a:
    cmpq    %r11, %r10
    jle     .Lskip4b
    xchgq   %r10, %r11
.Lskip4b:

    // 5) Compare (1,4), (3,6)
    cmpq    %r9, %rbx
    jle     .Lskip5a
    xchgq   %rbx, %r9
.Lskip5a:
    cmpq    %r11, %r8
    jle     .Lskip5b
    xchgq   %r8, %r11
.Lskip5b:

    // 6) Compare (2,4), (3,5)
    cmpq    %r9, %rdx
    jle     .Lskip6a
    xchgq   %rdx, %r9
.Lskip6a:
    cmpq    %r10, %r8
    jle     .Lskip6b
    xchgq   %r8, %r10
.Lskip6b:

    // 7) Compare (2,3)
    cmpq    %r8, %rdx
    jle     .Lskip7
    xchgq   %rdx, %r8
.Lskip7:

    // Store back
    movq    %rax, (%rsi,%rcx,8)
    movq    %rbx, 8(%rsi,%rcx,8)
    movq    %rdx, 16(%rsi,%rcx,8)
    movq    %r8, 24(%rsi,%rcx,8)
    movq    %r9, 32(%rsi,%rcx,8)
    movq    %r10, 40(%rsi,%rcx,8)
    movq    %r11, 48(%rsi,%rcx,8)
    movq    %r12, 56(%rsi,%rcx,8)

    // Next group
    addq    $1, %rcx
    decq    %rdi
    jnz     .Lgroup_loop

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
    .size sort8, .-sort8
