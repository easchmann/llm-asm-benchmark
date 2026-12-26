# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Computes tsteps iterations of:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Only interior elements (indices 1..n-2) are modified.

    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4

jacobi1d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r12   # r12 = tsteps
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = B

    # Number of interior elements: n - 2
    leaq    -2(%r13), %r11   # r11 = n - 2 (number of interior elements)

    # If no interior elements, just return
    testq   %r11, %r11
    jle     .Ldone

    # Precompute 1/3.0
    movsd   .Linvthree(%rip), %xmm1   # xmm1 = 1/3.0

    # Main loop over tsteps
    testq   %r12, %r12
    jle     .Ldone

.Ltstep_loop:
    # === First half: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2 ===
    # We iterate i from 1 to n-2 (inclusive)
    # Use a simple loop with index

    movq    $1, %r10          # r10 = i (current index)

.Lb_inner:
    # Load A[i-1], A[i], A[i+1]
    # A[i-1] is at r14 + (i-1)*8
    # A[i]   is at r14 + i*8
    # A[i+1] is at r14 + (i+1)*8

    leaq    -8(%r14, %r10, 8), %rax   # A + (i-1)*8
    movsd   (%rax), %xmm2
    leaq    0(%r14, %r10, 8), %rax    # A + i*8
    movsd   (%rax), %xmm3
    leaq    8(%r14, %r10, 8), %rax    # A + (i+1)*8
    movsd   (%rax), %xmm4

    # sum = A[i-1] + A[i] + A[i+1]
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    # result = sum * (1/3.0)
    mulsd   %xmm1, %xmm2

    # Store to B[i]
    leaq    0(%r15, %r10, 8), %rax    # B + i*8
    movsd   %xmm2, (%rax)

    incq    %r10
    cmpq    %r11, %r10
    jle     .Lb_inner

    # === Second half: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2 ===
    movq    $1, %r10

.La_inner:
    # Load B[i-1], B[i], B[i+1]
    leaq    -8(%r15, %r10, 8), %rax   # B + (i-1)*8
    movsd   (%rax), %xmm2
    leaq    0(%r15, %r10, 8), %rax    # B + i*8
    movsd   (%rax), %xmm3
    leaq    8(%r15, %r10, 8), %rax    # B + (i+1)*8
    movsd   (%rax), %xmm4

    # sum = B[i-1] + B[i] + B[i+1]
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    # result = sum * (1/3.0)
    mulsd   %xmm1, %xmm2

    # Store to A[i]
    leaq    0(%r14, %r10, 8), %rax    # A + i*8
    movsd   %xmm2, (%rax)

    incq    %r10
    cmpq    %r11, %r10
    jle     .La_inner

    decq    %r12
    testq   %r12, %r12
    jg      .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
    .Linvthree:
    .double 0x3FD5555555555555    # 1/3.0 in IEEE 754 double precision

    .section .note.GNU-stack,"",@progbits
