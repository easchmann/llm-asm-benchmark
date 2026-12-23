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
#   r8  = (unused)
#
# Registers we use:
#   tsteps: r12
#   n:      r13
#   A:      r14
#   B:      r15
#   inner i: rax (index, 0-based into the interior)
#   loop limit: n-2 elements in interior
#
# We'll iterate over the interior elements (indices 1 through n-2).
# For each i in [1, n-2]:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
# Then:
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

# We'll use scalar SSE2 for simplicity, or AVX2 for wider processing.
# Let's use scalar approach first for clarity, then maybe optimize.
#
# Actually, let's use a clean scalar implementation with SSE2.

# Constants:
# 1.0 / 3.0 = 0x3FD5555555555555

    .p2align 4
jacobi1d:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Set up our registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If tsteps <= 0 or n < 3, just return (but problem says tsteps >= 1, n >= 3)
    cmpq    $1, %r12
    jle     .Lend
    cmpq    $3, %r13
    jl      .Lend

    # Pre-compute 1/3 in an XMM register
    movsd   .LC1, %xmm0     # xmm0 = 1.0/3.0

.Ltstep_loop:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
    # i ranges from 1 to n-2, that's (n-2) - 1 + 1 = n-2 iterations
    # Let inner_count = n - 2
    movq    %r13, %rax
    subq    $2, %rax        # rax = n - 2 (number of interior elements)

    # Pointer setup: for i=1, A[i-1] = A[0], A[i] = A[1], A[i+1] = A[2]
    # We'll iterate with a counter.
    # Let's use rax as the counter for interior elements.
    # For each interior element j (0-based from 0 to n-3), i = j+1
    #   A[i-1] = A[j], A[i] = A[j+1], A[i+1] = A[j+2]
    #   B[i] = B[j+1]

    # Use r11 as the interior index j from 0 to n-3
    movq    %rax, %r11      # r11 = n-2 (we'll decrement)
    # Start pointers:
    # src1 = A + 0 (A[j])
    # src2 = A + 1 (A[j+1])
    # src3 = A + 2 (A[j+2])
    # dst  = B + 1 (B[j+1])
    leaq    (%r14), %r8       # r8 = A + 0
    leaq    8(%r14), %r9      # r9 = A + 1
    leaq    16(%r14), %r10    # r10 = A + 2
    leaq    8(%r15), %rbx     # rbx = B + 1

    testq   %r11, %r11
    jle     .Lfirst_pass_done

.Lfirst_pass_body:
    # Load A[j], A[j+1], A[j+2]
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    # sum = A[j] + A[j+1]
    addsd   %xmm2, %xmm1
    # sum = sum + A[j+2]
    addsd   %xmm3, %xmm1
    # result = sum * (1/3)
    mulsd   %xmm0, %xmm1

    # Store to B[j+1]
    movsd   %xmm1, (%rbx)

    # Advance pointers by 8
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %rbx

    decq    %r11
    jg      .Lfirst_pass_body

.Lfirst_pass_done:

    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
    # Same structure but B -> A
    movq    %r13, %rax
    subq    $2, %rax        # rax = n - 2
    movq    %rax, %r11      # r11 = n-2

    leaq    (%r15), %r8       # r8 = B + 0
    leaq    8(%r15), %r9      # r9 = B + 1
    leaq    16(%r15), %r10    # r10 = B + 2
    leaq    8(%r14), %rbx     # rbx = A + 1

    testq   %r11, %r11
    jle     .Lsecond_pass_done

.Lsecond_pass_body:
    # Load B[j], B[j+1], B[j+2]
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    # sum = B[j] + B[j+1]
    addsd   %xmm2, %xmm1
    # sum = sum + B[j+2]
    addsd   %xmm3, %xmm1
    # result = sum * (1/3)
    mulsd   %xmm0, %xmm1

    # Store to A[j+1]
    movsd   %xmm1, (%rbx)

    # Advance pointers by 8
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
