    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up our registers
    movq    %rdi, %r14      # tsteps
    movq    %rsi, %r15      # n
    movq    %rdx, %rbx      # A
    movq    %rcx, %r12      # B

    # If n < 3, return immediately. But problem says n >= 3.
    cmpq    $3, %r15
    jbe     .Lcleanup

    # count = n - 2 (number of interior points)
    subq    $2, %r15        # r15 = n - 2

    # Load 1/3.0 into xmm3
    movsd   .LC0, %xmm3

.Louter:
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # Iterate i from 1 to n-2

    movq    $1, %r13        # i = 1
    movq    %r15, %r11      # r11 = count = n-2 (use r11 as counter, it's caller-saved)

.Lpass1_inner:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # A[i-1] is at A + (i-1)*8
    # A[i]   is at A + i*8
    # A[i+1] is at A + (i+1)*8

    # Load A[i-1], A[i], A[i+1]
    leaq    0(,%r13,8), %r10  # r10 = i*8
    leaq    -8(%r10), %r9     # r9 = (i-1)*8
    leaq    8(%r10), %r8      # r8 = (i+1)*8

    movsd   (%rbx,%r9), %xmm0   # xmm0 = A[i-1]
    movsd   (%rbx,%r10), %xmm1  # xmm1 = A[i]
    movsd   (%rbx,%r8), %xmm2   # xmm2 = A[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0    # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3: multiply by (1/3)
    mulsd   %xmm3, %xmm0    # xmm0 = (A[i-1] + A[i] + A[i+1]) / 3

    # Store to B[i]
    movsd   %xmm0, (%r12,%r10)

    incq    %r13            # i++
    decq    %r11            # count--
    jne     .Lpass1_inner

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq    $1, %r13        # i = 1
    movq    %r15, %r11      # r11 = count = n-2

.Lpass2_inner:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # B[i-1] is at B + (i-1)*8
    # B[i]   is at B + i*8
    # B[i+1] is at B + (i+1)*8

    leaq    0(,%r13,8), %r10  # r10 = i*8
    leaq    -8(%r10), %r9     # r9 = (i-1)*8
    leaq    8(%r10), %r8      # r8 = (i+1)*8

    movsd   (%r12,%r9), %xmm0   # xmm0 = B[i-1]
    movsd   (%r12,%r10), %xmm1  # xmm1 = B[i]
    movsd   (%r12,%r8), %xmm2   # xmm2 = B[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0    # xmm0 = B[i-1] + B[i] + B[i+1]

    mulsd   %xmm3, %xmm0    # xmm0 = (B[i-1] + B[i] + B[i+1]) / 3

    # Store to A[i]
    movsd   %xmm0, (%rbx,%r10)

    incq    %r13            # i++
    decq    %r11            # count--
    jne     .Lpass2_inner

    decq    %r14            # tsteps--
    jne     .Louter

.Lcleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .quad   0x3FD5555555555555  # 1.0/3.0 = 0.3333...

    .section .note.GNU-stack,"",@progbits
