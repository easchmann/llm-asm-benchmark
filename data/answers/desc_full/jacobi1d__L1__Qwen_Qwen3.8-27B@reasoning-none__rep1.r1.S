    .text
    .globl jacobi1d
    .type   jacobi1d, @function

    # System V x86-64 calling convention:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up registers
    # %r12 = tsteps
    # %r13 = n
    # %r14 = A
    # %r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # n >= 3, tsteps >= 1
    # Number of interior points: m = n - 2
    # We loop over tsteps iterations.
    # Each iteration has two phases:
    #   Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for i=1..n-2
    #   Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for i=1..n-2

    # Compute m = n - 2
    subq    $2, %r13          # %r13 = m = n - 2

    # Outer loop counter
    movq    %r12, %r8         # %r8 = remaining tsteps

    # Set up the 3.0 constant in xmm0
    movsd   .LC0, %xmm0       # 3.0

.Louter:
    # Phase 1: compute B from A
    # For i = 1 to n-2:
    #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0

    movq    %r13, %r9         # %r9 = remaining interior elements

    movq    %r14, %rax        # rax = A (points to A[0])
    leaq    8(%r15), %rbx     # rbx = B + 8 (points to B[1])

.Lp1_loop:
    # Load A[i-1], A[i], A[i+1]
    movsd   (%rax), %xmm1       # A[i-1]
    movsd   8(%rax), %xmm2      # A[i]
    movsd   16(%rax), %xmm3     # A[i+1]

    # Sum
    addsd   %xmm2, %xmm1        # xmm1 = A[i-1] + A[i]
    addsd   %xmm3, %xmm1        # xmm1 = A[i-1] + A[i] + A[i+1]

    # Divide by 3
    divsd   %xmm0, %xmm1        # xmm1 = (A[i-1] + A[i] + A[i+1]) / 3.0

    # Store to B[i]
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    jne     .Lp1_loop

    # Phase 2: compute A from B
    # For i = 1 to n-2:
    #   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

    movq    %r13, %r9         # %r9 = remaining interior elements
    movq    %r15, %rax        # rax = B (points to B[0])
    leaq    8(%r14), %rbx     # rbx = A + 8 (points to A[1])

.Lp2_loop:
    # Load B[i-1], B[i], B[i+1]
    movsd   (%rax), %xmm1       # B[i-1]
    movsd   8(%rax), %xmm2      # B[i]
    movsd   16(%rax), %xmm3     # B[i+1]

    # Sum
    addsd   %xmm2, %xmm1        # xmm1 = B[i-1] + B[i]
    addsd   %xmm3, %xmm1        # xmm1 = B[i-1] + B[i] + B[i+1]

    # Divide by 3
    divsd   %xmm0, %xmm1        # xmm1 = (B[i-1] + B[i] + B[i+1]) / 3.0

    # Store to A[i]
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    jne     .Lp2_loop

    # Decrement outer loop counter
    decq    %r8
    jne     .Louter

    # Restore registers and return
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
    .long   0x00000000
    .long   0x40080000        # 3.0 as IEEE 754 double
    .text
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
