    .section .rodata
    .p2align 3
.Linv3:
    .quad   0x3F55555555555555   # 1.0/3.0

    .globl jacobi1d
    .text
    .p2align 4
jacobi1d:
    # System V x86-64:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save callee-saved registers we'll use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9

    # Save arguments into callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Number of interior elements: n - 2
    subq    $2, %r13        # r13 = n - 2

    # Check if there are any interior elements
    cmpq    $0, %r13
    jle     .Ldone          # if n <= 2, nothing to do

    # Precompute 1.0/3.0
    movsd   .Linv3(%rip), %xmm0   # xmm0 = 1/3.0

.Lt_outer:
    # t loop: for t = 0 to tsteps-1

    # Inner loop 1: for i = 1 to n-2, B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i ranges from 1 to n-2 inclusive

    movq    $1, %r10        # i = 1

.Lb_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Compute offset = i * 8
    movq    %r10, %r11
    salq    $3, %r11          # r11 = i * 8

    # Pointers:
    # A[i-1] = A + (i-1)*8 = A + i*8 - 8
    # A[i]   = A + i*8
    # A[i+1] = A + (i+1)*8 = A + i*8 + 8
    # B[i]   = B + i*8

    leaq    (%r14, %r11), %r8   # r8 = A + i*8
    leaq    (%r15, %r11), %r9   # r9 = B + i*8

    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%r8), %xmm1   # xmm1 = A[i-1]
    movsd   (%r8),   %xmm2   # xmm2 = A[i]
    movsd   8(%r8),  %xmm3   # xmm3 = A[i+1]

    # Sum: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1      # xmm1 = A[i-1] + A[i]
    addsd   %xmm3, %xmm1      # xmm1 = A[i-1] + A[i] + A[i+1]

    # Multiply by 1/3
    mulsd   %xmm0, %xmm1      # xmm1 = (sum) / 3

    # Store to B[i]
    movsd   %xmm1, (%r9)

    # Increment i
    incq    %r10
    # Loop while i <= n-2, i.e., i <= r13
    cmpq    %r13, %r10
    jle     .Lb_loop

    # Inner loop 2: for i = 1 to n-2, A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq    $1, %r10        # i = 1

.La_loop:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # Compute offset = i * 8
    movq    %r10, %r11
    salq    $3, %r11          # r11 = i * 8

    # Pointers:
    # B[i-1] = B + (i-1)*8 = B + i*8 - 8
    # B[i]   = B + i*8
    # B[i+1] = B + (i+1)*8 = B + i*8 + 8
    # A[i]   = A + i*8

    leaq    (%r15, %r11), %r8   # r8 = B + i*8
    leaq    (%r14, %r11), %r9   # r9 = A + i*8

    # Load B[i-1], B[i], B[i+1]
    movsd   -8(%r8), %xmm1   # xmm1 = B[i-1]
    movsd   (%r8),   %xmm2   # xmm2 = B[i]
    movsd   8(%r8),  %xmm3   # xmm3 = B[i+1]

    # Sum: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1      # xmm1 = B[i-1] + B[i]
    addsd   %xmm3, %xmm1      # xmm1 = B[i-1] + B[i] + B[i+1]

    # Multiply by 1/3
    mulsd   %xmm0, %xmm1      # xmm1 = (sum) / 3

    # Store to A[i]
    movsd   %xmm1, (%r9)

    # Increment i
    incq    %r10
    # Loop while i <= n-2, i.e., i <= r13
    cmpq    %r13, %r10
    jle     .La_loop

    # Decrement tsteps counter
    decq    %r12
    jne     .Lt_outer

.Ldone:
    # Restore callee-saved registers
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
