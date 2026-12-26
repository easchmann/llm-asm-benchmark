# x86-64 Linux, System V calling convention
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Registers on entry:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# We use:
#   %r12 = tsteps (countdown)
#   %r13 = n (number of elements)
#   %r14 = A pointer
#   %r15 = B pointer
#
# For the inner loop over interior points 1..n-2:
#   %rbx = index i (current element)

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # number of interior points = n - 2
    # We'll compute the loop bound: we iterate i from 1 to n-2 (inclusive)
    # So the count of interior points is n - 2
    # But let's think in terms of loop: for i = 1; i < n-1; i++
    # i.e., i ranges 1, 2, ..., n-2
    # Number of iterations = n - 2

    # Check if there are any interior points
    cmpq    $3, %r13
    jl      .Ldone            # if n < 3, but problem says n >= 3, so this is safe

    # Main loop over tsteps
.Ltstep_loop:
    # First sub-step: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    movq    $1, %rbx          # i = 1
.Lb_step_inner:
    # A[i-1] is at A + (i-1)*8
    # A[i] is at A + i*8
    # A[i+1] is at A + (i+1)*8
    # B[i] is at B + i*8

    # Load A[i-1], A[i], A[i+1]
    leaq    (%r14, %rbx, 8), %rax   # A + i*8 (this is A[i])
    movsd   -8(%rax), %xmm0          # A[i-1]
    movsd   (%rax), %xmm1            # A[i]
    movsd   8(%rax), %xmm2           # A[i+1]

    # Sum: A[i-1] + A[i] + A[i+1]
    addsd   %xmm1, %xmm0             # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0             # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3
    movsd   .LC0, %xmm1              # 3.0
    divsd   %xmm1, %xmm0             # xmm0 = sum / 3

    # Store to B[i]
    leaq    (%r15, %rbx, 8), %rax
    movsd   %xmm0, (%rax)

    # Increment i
    incq    %rbx
    # Loop while i < n-1, i.e., i <= n-2
    # i < n-1  <=>  rbx < r13 - 1
    leaq    -1(%r13), %r11
    cmpq    %r11, %rbx
    jl      .Lb_step_inner

    # Second sub-step: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq    $1, %rbx
.La_step_inner:
    # B[i-1] is at B + (i-1)*8
    # B[i] is at B + i*8
    # B[i+1] is at B + (i+1)*8
    # A[i] is at A + i*8

    leaq    (%r15, %rbx, 8), %rax    # B + i*8 (this is B[i])
    movsd   -8(%rax), %xmm0           # B[i-1]
    movsd   (%rax), %xmm1            # B[i]
    movsd   8(%rax), %xmm2           # B[i+1]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    # Divide by 3
    movsd   .LC0, %xmm1
    divsd   %xmm1, %xmm0

    # Store to A[i]
    leaq    (%r14, %rbx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rbx
    leaq    -1(%r13), %r11
    cmpq    %r11, %rbx
    jl      .La_step_inner

    # Decrement tsteps
    decq    %r12
    jg      .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .long   0
    .long   1074
    # That's not right. Let me use a proper constant.
    # Actually, let me just use .quad for the double 3.0

    .text
    # Actually, let me restructure to use a .rodata properly

    .section .rodata
.LC0:
    .quad   4611686018427387904  # 3.0 in IEEE 754 double: 0x4008000000000000 = 4611686018427387904

    .size jacobi1d, .-jacobi1d
