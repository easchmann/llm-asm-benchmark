    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# We perform tsteps iterations, each consisting of two passes:
#   Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
#   Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2

    .p2align 4
jacobi1d:
    # Save callee-saved registers we use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Load arguments
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Pre-compute 1/3.0 in xmm0
    movsd   .LC1, %xmm0     # xmm0 = 1.0/3.0

    # If tsteps <= 0, just return
    cmpq    $0, %r12
    jle     .Lend

.Ltstep_loop:
    # Interior element count: indices 1 to n-2, that's n-2 elements
    # We'll use r11 as a counter for the interior elements
    movq    %r13, %r11
    subq    $2, %r11        # r11 = n - 2

    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # For j = 0 to n-3 (interior index), i = j+1
    #   A[i-1] = A[j], A[i] = A[j+1], A[i+1] = A[j+2]
    #   B[i] = B[j+1]
    leaq    (%r14), %r8       # r8 = &A[0]
    leaq    8(%r14), %r9      # r9 = &A[1]
    leaq    16(%r14), %r10    # r10 = &A[2]
    leaq    8(%r15), %rbx     # rbx = &B[1]

    testq   %r11, %r11
    jle     .Lfirst_pass_done

.Lfirst_pass_body:
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rbx)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %rbx

    decq    %r11
    jg      .Lfirst_pass_body

.Lfirst_pass_done:

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    # For j = 0 to n-3 (interior index), i = j+1
    #   B[i-1] = B[j], B[i] = B[j+1], B[i+1] = B[j+2]
    #   A[i] = A[j+1]
    movq    %r13, %r11
    subq    $2, %r11        # r11 = n - 2

    leaq    (%r15), %r8       # r8 = &B[0]
    leaq    8(%r15), %r9      # r9 = &B[1]
    leaq    16(%r15), %r10    # r10 = &B[2]
    leaq    8(%r14), %rbx     # rbx = &A[1]

    testq   %r11, %r11
    jle     .Lsecond_pass_done

.Lsecond_pass_body:
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rbx)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %rbx

    decq    %r11
    jg      .Lsecond_pass_body

.Lsecond_pass_done:

    decq    %r12
    jg      .Ltstep_loop

.Lend:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC1:
    .quad   0x3FD5555555555555  # 1.0 / 3.0

    .section .note.GNU-stack,"",@progbits
