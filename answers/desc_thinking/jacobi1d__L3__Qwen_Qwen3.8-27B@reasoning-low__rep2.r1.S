    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC_third:
    .quad   0x3FD5555555555555

    .text
jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    movsd   .LC_third(%rip), %xmm0   # xmm0 = 1.0/3.0

.Louter:
    testq   %r12, %r12
    jle     .Ldone

    # Phase 1: for i = 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    %r14, %rax              # rax = &A[0] (points to A[i-1] for i=1)
    leaq    8(%r15), %rcx           # rcx = &B[1]
    movq    %r13, %rsi              # loop count = n - 2
    subq    $2, %rsi

.Lp1:
    testq   %rsi, %rsi
    jle     .Lp2
    movsd   8(%rax), %xmm1          # A[i]
    addsd   (%rax), %xmm1           # + A[i-1]
    addsd   16(%rax), %xmm1         # + A[i+1]
    mulsd   %xmm0, %xmm1            # * (1/3)
    movsd   %xmm1, (%rcx)           # B[i] = result
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rsi
    jmp     .Lp1

.Lp2:
    # Phase 2: for i = 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    %r15, %rax              # rax = &B[0]
    leaq    8(%r14), %rcx           # rcx = &A[1]
    movq    %r13, %rsi
    subq    $2, %rsi

.Lp2loop:
    testq   %rsi, %rsi
    jle     .Ldec
    movsd   8(%rax), %xmm1          # B[i]
    addsd   (%rax), %xmm1           # + B[i-1]
    addsd   16(%rax), %xmm1         # + B[i+1]
    mulsd   %xmm0, %xmm1            # * (1/3)
    movsd   %xmm1, (%rcx)           # A[i] = result
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rsi
    jmp     .Lp2loop

.Ldec:
    decq    %r12
    jmp     .Louter

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
