    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # System V calling convention:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    #
    # We need to run tsteps steps. Each step:
    #   Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    #   Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2

    # Save callee-saved registers we'll use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # r12 = tsteps
    mov    %rsi, %r13      # r13 = n
    mov    %rdx, %r14      # r14 = A
    mov    %rcx, %r15      # r15 = B

    # n is at least 3, so n-2 is at least 1.
    # Number of interior points = n - 2
    lea    -2(%r13), %rax  # rax = n - 2 (number of interior points)

    # Outer loop over tsteps
.Louter_loop:
    # Phase 1: compute B[i] from A for i = 1..n-2
    # We'll process elements one at a time for simplicity and correctness.

    # Interior: i from 1 to n-2 inclusive
    # So i < n-1 (exclusive upper bound)
    mov    $1, %rcx          # rcx = i (current index, starting at 1)
    lea    -1(%r13), %r8     # r8 = n-1 (exclusive upper bound)

    cmp    %r8, %rcx
    jge    .Lphase1_done

.Lphase1_loop:
    # Load A[i-1], A[i], A[i+1]
    # A is at %r14
    # A[i-1] is at A + 8*(i-1) = A + 8*i - 8
    # A[i] is at A + 8*i
    # A[i+1] is at A + 8*i + 8

    # Compute offsets
    lea    8*(%rcx), %rsi    # rsi = 8*i (offset in bytes)

    movsd  -8(%r14, %rsi), %xmm0   # A[i-1]
    movsd  0(%r14, %rsi), %xmm1    # A[i]
    movsd  8(%r14, %rsi), %xmm2    # A[i+1]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    # Divide by 3: multiply by 1/3
    movsd  .Lone_third(%rip), %xmm3
    mulsd  %xmm3, %xmm0

    # Store to B[i]
    movsd  %xmm0, 0(%r15, %rsi)

    inc    %rcx
    cmp    %r8, %rcx
    jl     .Lphase1_loop
.Lphase1_done:

    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    mov    $1, %rcx          # rcx = i
    cmp    %r8, %rcx
    jge    .Lphase2_done

.Lphase2_loop:
    # Load B[i-1], B[i], B[i+1]
    # B is at %r15
    lea    8*(%rcx), %rsi    # rsi = 8*i

    movsd  -8(%r15, %rsi), %xmm0   # B[i-1]
    movsd  0(%r15, %rsi), %xmm1    # B[i]
    movsd  8(%r15, %rsi), %xmm2    # B[i+1]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    movsd  .Lone_third(%rip), %xmm3
    mulsd  %xmm3, %xmm0

    # Store to A[i]
    movsd  %xmm0, 0(%r14, %rsi)

    inc    %rcx
    cmp    %r8, %rcx
    jl     .Lphase2_loop
.Lphase2_done:

    # Decrement tsteps
    dec    %r12
    jne    .Louter_loop

    # Restore registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lone_third:
    .long 0x3FC5555555555555  # 1/3 in double precision

    .size jacobi1d, .-jacobi1d
