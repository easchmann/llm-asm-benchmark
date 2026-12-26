    .globl atax
    .text
    .type atax, @function

atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbx      # y
    movq    %r9,  %rbp      # tmp

    # Step 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    xorq    %rax, %rax
    cmpq    %r12, %rax
    je      .Lstep2

.Lrow_loop:
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%r14, %rdx, 8), %rdx
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx

.Linner1:
    movsd   (%rdx, %rcx, 8), %xmm1
    mulsd   (%r15, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jne     .Linner1

    movsd   %xmm0, (%rbp, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lrow_loop

.Lstep2:
    # Step 2: y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    xorq    %rax, %rax
    cmpq    %r13, %rax
    je      .Ldone

.Lcol_loop:
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx

.Linner2:
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx
    movsd   (%r14, %rdx, 1), %xmm1
    mulsd   (%rbp, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Linner2

    movsd   %xmm0, (%rbx, %rax, 8)
    incq    %rax
    cmpq    %r13, %rax
    jne     .Lcol_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
