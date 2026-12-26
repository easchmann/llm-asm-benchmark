    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx

jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    xorl    %ebx, %ebx          # t = 0
.Louter_loop:
    # r8 = n - 2 (number of interior elements)
    movq    %r13, %r8
    subq    $2, %r8

    # First inner loop: for i = 1 to n-2:
    #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq    $1, %rax            # i = 1
    cmpq    %rax, %r8
    jl      .Lno_first_loop     # if n-2 < 1 (should not happen)
.Lfirst_loop:
    movsd   -8(%r14,%rax,8), %xmm0   # A[i-1]
    addsd   (%r14,%rax,8), %xmm0     # + A[i]
    addsd   8(%r14,%rax,8), %xmm0    # + A[i+1]
    divsd   .Lthree(%rip), %xmm0     # / 3.0
    movsd   %xmm0, (%r15,%rax,8)     # B[i] = result
    incq    %rax
    cmpq    %r8, %rax
    jle     .Lfirst_loop
.Lno_first_loop:

    # Second inner loop: for i = 1 to n-2:
    #   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq    $1, %rax            # i = 1
    cmpq    %rax, %r8
    jl      .Lno_second_loop
.Lsecond_loop:
    movsd   -8(%r15,%rax,8), %xmm0   # B[i-1]
    addsd   (%r15,%rax,8), %xmm0     # + B[i]
    addsd   8(%r15,%rax,8), %xmm0    # + B[i+1]
    divsd   .Lthree(%rip), %xmm0     # / 3.0
    movsd   %xmm0, (%r14,%rax,8)     # A[i] = result
    incq    %rax
    cmpq    %r8, %rax
    jle     .Lsecond_loop
.Lno_second_loop:

    incq    %rbx                # t++
    cmpq    %r12, %rbx
    jl      .Louter_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
