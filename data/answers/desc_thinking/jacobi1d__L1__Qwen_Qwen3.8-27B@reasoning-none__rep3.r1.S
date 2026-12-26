.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $16, %rsp

    # System V AMD64 calling convention:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r12        # r12 = B

    # Check if tsteps <= 0
    cmpq    $0, %r15
    jle     .done

    # Set up 1/3 constant in an XMM register
    # 1/3 = 0x3FD5555555555555
    movabs  $0x3FD5555555555555, %rax
    movq    %rax, -8(%rsp)
    movsd   -8(%rsp), %xmm0   # xmm0 = 1/3

    # Save 1/3 to a register that we can preserve across loops
    # We'll use %xmm0 for the constant throughout
    # But we need to save it since we'll modify other xmm registers
    # Let's just reload it from stack when needed, or move to another xmm

    # Outer loop counter
    movq    %r15, %r8         # r8 = remaining tsteps

.outer_loop:
    # Inner loop 1: for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Use pointer-based approach
    # A_ptr starts at A[0], B_ptr starts at B[1]
    # Each iteration: load 3 consecutive doubles from A, compute, store to B
    # Advance both pointers by 8 bytes
    # Number of iterations: n - 2

    leaq    (%r13), %rax      # rax = &A[0]
    leaq    8(%r12), %rbx     # rbx = &B[1]
    movq    %r14, %r9         # r9 = n, will use as count

    # Count of iterations = n - 2
    leaq    -2(%r14), %r9     # r9 = n - 2

    testq   %r9, %r9
    jle     .inner2_start     # If no interior points, skip (but n>=3 so n-2>=1)

.inner1_loop:
    # Load A[i-1], A[i], A[i+1] from rax
    # rax points to A[i-1]
    movsd   (%rax), %xmm1     # A[i-1]
    movsd   8(%rax), %xmm2    # A[i]
    movsd   16(%rax), %xmm3   # A[i+1]

    # Sum: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    # Multiply by 1/3
    # Reload 1/3
    movsd   -8(%rsp), %xmm4
    mulsd   %xmm4, %xmm1

    # Store to B[i] (rbx points to B[i])
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    testq   %r9, %r9
    jg      .inner1_loop

.inner2_start:
    # Inner loop 2: for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # B_ptr starts at B[0], A_ptr starts at A[1]

    leaq    (%r12), %rax      # rax = &B[0]
    leaq    8(%r13), %rbx     # rbx = &A[1]
    leaq    -2(%r14), %r9     # r9 = n - 2

    testq   %r9, %r9
    jle     .decrement_outer

.inner2_loop:
    # Load B[i-1], B[i], B[i+1] from rax
    # rax points to B[i-1]
    movsd   (%rax), %xmm1     # B[i-1]
    movsd   8(%rax), %xmm2    # B[i]
    movsd   16(%rax), %xmm3   # B[i+1]

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    # Multiply by 1/3
    movsd   -8(%rsp), %xmm4
    mulsd   %xmm4, %xmm1

    # Store to A[i] (rbx points to A[i])
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    testq   %r9, %r9
    jg      .inner2_loop

.decrement_outer:
    decq    %r8
    testq   %r8, %r8
    jg      .outer_loop

.done:
    addq    $16, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
