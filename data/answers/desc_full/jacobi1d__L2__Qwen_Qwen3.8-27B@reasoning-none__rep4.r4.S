# x86-64 Linux, System V calling convention
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Registers on entry:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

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

    # Check if there are any interior points (n >= 3 guaranteed, but handle edge case)
    cmpq    $3, %r13
    jl      .Ldone

    # Pre-compute the 1/3 constant
    movsd   .LC0, %xmm3       # xmm3 = 1/3.0, we'll use multiplication instead of division

    # Main loop over tsteps
.Ltstep_loop:
    # First sub-step: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    movq    $1, %rbx          # i = 1
.Lb_step_inner:
    # A[i-1] is at A + (i-1)*8
    # A[i] is at A + i*8
    # A[i+1] is at A + (i+1)*8
    # B[i] is at B + i*8

    leaq    (%r14, %rbx, 8), %rax   # A + i*8 (this is A[i])
    movsd   -8(%rax), %xmm0          # A[i-1]
    movsd   (%rax), %xmm1            # A[i]
    movsd   8(%rax), %xmm2           # A[i+1]

    # Sum: A[i-1] + A[i] + A[i+1]
    addsd   %xmm1, %xmm0             # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0             # xmm0 = A[i-1] + A[i] + A[i+1]

    # Multiply by 1/3
    mulsd   %xmm3, %xmm0             # xmm0 = sum / 3

    # Store to B[i]
    leaq    (%r15, %rbx, 8), %rax
    movsd   %xmm0, (%rax)

    # Increment i
    incq    %rbx
    # Loop while i < n-1, i.e., i <= n-2
    leaq    -1(%r13), %r11
    cmpq    %r11, %rbx
    jl      .Lb_step_inner

    # Second sub-step: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq    $1, %rbx
.La_step_inner:
    leaq    (%r15, %rbx, 8), %rax    # B + i*8 (this is B[i])
    movsd   -8(%rax), %xmm0           # B[i-1]
    movsd   (%rax), %xmm1            # B[i]
    movsd   8(%rax), %xmm2           # B[i+1]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    # Multiply by 1/3
    mulsd   %xmm3, %xmm0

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
    .align 8
.LC0:
    # 1/3.0 in IEEE 754 double: 0x3FDC555555555555
    .quad   4607182418800017409

    .size jacobi1d, .Ldone - jacobi1d
