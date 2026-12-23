    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # B

    testq   %r15, %r15
    jle     .Lend

.Louter_loop:
    leaq    -2(%r14), %rbx  # rbx = n - 2

    testq   %rbx, %rbx
    jle     .Louter_done

    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq    $1, %r8

.Lpass1:
    leaq    (%r12, %r8, 8), %rax
    movsd   -8(%rax), %xmm0
    movsd   (%rax), %xmm1
    movsd   8(%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   .LC3, %xmm0

    leaq    (%r13, %r8, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %r8
    decq    %rbx
    jne     .Lpass1

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    leaq    -2(%r14), %rbx
    movq    $1, %r8

.Lpass2:
    leaq    (%r13, %r8, 8), %rax
    movsd   -8(%rax), %xmm0
    movsd   (%rax), %xmm1
    movsd   8(%rax), %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   .LC3, %xmm0

    leaq    (%r12, %r8, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %r8
    decq    %rbx
    jne     .Lpass2

.Louter_done:
    decq    %r15
    jne     .Louter_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC3:
    .double 3.0
