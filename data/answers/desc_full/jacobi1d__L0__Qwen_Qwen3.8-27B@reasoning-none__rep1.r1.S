    .globl jacobi1d
    .text
    .p2align 4

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Callee-saved registers to preserve: rbx, rbp, r12-r15, xmm6-xmm15
# (xmm0-5 are caller-saved in System V, so we can use them freely)

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the arguments in callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Check if tsteps is 0 or negative, return if so
    cmpq    $0, %r12
    jle     .Ldone

    # Compute n-1 for the inner loop upper bound
    # We loop i from 1 to n-2 inclusive
    leaq    -1(%r13), %r8   # r8 = n - 1

    # We'll use a constant 3.0 stored on the stack for division
    # But actually, let's just use an immediate approach or load from .rodata
    # Let's load 3.0 from .rodata into xmm3 once before the loop

    # Load 3.0 into xmm3
    movsd   .Lconst3(%rip), %xmm3

    # Outer loop: tsteps times
.Louter_loop:
    # --- First inner loop: compute B[i] from A ---
    # i goes from 1 to n-2 (i.e., i < n-1)
    movq    $1, %r10           # i = 1

    # Upper bound: i < n-1
    cmpq    %r8, %r10
    jge     .Lskip_first_inner

.Lfirst_inner:
    # A[i-1], A[i], A[i+1]
    # A base is in r14, index i is in r10
    leaq    (%r14,%r10,8), %rax  # rax = A + 8*i

    movsd   -8(%rax), %xmm0       # xmm0 = A[i-1]
    movsd   (%rax), %xmm1         # xmm1 = A[i]
    movsd   8(%rax), %xmm2        # xmm2 = A[i+1]

    # Add them up
    addsd   %xmm1, %xmm0          # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0          # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3.0
    divsd   %xmm3, %xmm0          # xmm0 = sum / 3.0

    # Store to B[i]
    leaq    (%r15,%r10,8), %rax  # rax = B + 8*i
    movsd   %xmm0, (%rax)        # B[i] = xmm0

    # Increment i
    incq    %r10
    cmpq    %r8, %r10            # i < n-1 ?
    jl      .Lfirst_inner

.Lskip_first_inner:

    # --- Second inner loop: compute A[i] from B ---
    # i goes from 1 to n-2 (i.e., i < n-1)
    movq    $1, %r10           # i = 1

    cmpq    %r8, %r10
    jge     .Lskip_second_inner

.Lsecond_inner:
    # B[i-1], B[i], B[i+1]
    # B base is in r15, index i is in r10
    leaq    (%r15,%r10,8), %rax  # rax = B + 8*i

    movsd   -8(%rax), %xmm0       # xmm0 = B[i-1]
    movsd   (%rax), %xmm1         # xmm1 = B[i]
    movsd   8(%rax), %xmm2        # xmm2 = B[i+1]

    # Add them up
    addsd   %xmm1, %xmm0          # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0          # xmm0 = B[i-1] + B[i] + B[i+1]

    # Divide by 3.0
    divsd   %xmm3, %xmm0          # xmm0 = sum / 3.0

    # Store to A[i]
    leaq    (%r14,%r10,8), %rax  # rax = A + 8*i
    movsd   %xmm0, (%rax)        # A[i] = xmm0

    # Increment i
    incq    %r10
    cmpq    %r8, %r10            # i < n-1 ?
    jl      .Lsecond_inner

.Lskip_second_inner:

    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.Lconst3:
    .quad   0x4008000000000000  # 3.0 as double
