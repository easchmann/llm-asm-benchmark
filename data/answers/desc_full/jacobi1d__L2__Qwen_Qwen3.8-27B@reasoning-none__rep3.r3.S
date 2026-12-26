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
    movq    %rdi, %r14      # r14 = tsteps
    movq    %rsi, %r15      # r15 = n
    movq    %rdx, %rbx      # rbx = A
    movq    %rcx, %r12      # r12 = B

    # If n < 3, return immediately (problem says n >= 3, but be safe)
    cmpq    $3, %r15
    jb      .Lcleanup

    # number of interior points
    movq    %r15, %r13
    subq    $2, %r13        # r13 = n - 2

    # If no interior points, return
    testq   %r13, %r13
    jle     .Lcleanup

.Louter:
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
    # We'll iterate with i from 1 to n-2.
    # Use r11 as the current index i.
    movq    $1, %r11        # r11 = i = 1
    movq    %r13, %r10      # r10 = count of interior points remaining

.Lpass1_inner:
    # A[i-1] at rbx + (r11-1)*8
    # A[i]   at rbx + r11*8
    # A[i+1] at rbx + (r11+1)*8
    
    leaq    0(,%r11,8), %r8  # r8 = r11 * 8
    leaq    -8(%r8), %r9     # r9 = (r11-1)*8
    leaq    8(%r8), %r10     # r10 = (r11+1)*8
    
    movsd   (%rbx,%r9), %xmm0   # A[i-1]
    movsd   (%rbx,%r8), %xmm1   # A[i]
    movsd   (%rbx,%r10), %xmm2  # A[i+1]
    
    addsd   %xmm1, %xmm0    # A[i-1] + A[i]
    addsd   %xmm2, %xmm0    # A[i-1] + A[i] + A[i+1]
    
    # Divide by 3
    mulsd   .LC0, %xmm0     # * (1/3)
    
    # Store to B[i]
    movsd   %xmm0, (%r12,%r8)
    
    incq    %r11            # i++
    decq    %r13            # remaining--
    jne     .Lpass1_inner

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
    movq    $1, %r11        # r11 = i = 1
    movq    %r15, %r13      # r13 = n, then subtract 2
    subq    $2, %r13        # r13 = n - 2 = count

.Lpass2_inner:
    leaq    0(,%r11,8), %r8  # r8 = r11 * 8
    leaq    -8(%r8), %r9     # r9 = (r11-1)*8
    leaq    8(%r8), %r10     # r10 = (r11+1)*8
    
    movsd   (%r12,%r9), %xmm0   # B[i-1]
    movsd   (%r12,%r8), %xmm1   # B[i]
    movsd   (%r12,%r10), %xmm2  # B[i+1]
    
    addsd   %xmm1, %xmm0    # B[i-1] + B[i]
    addsd   %xmm2, %xmm0    # B[i-1] + B[i] + B[i+1]
    
    mulsd   .LC0, %xmm0     # * (1/3)
    
    # Store to A[i]
    movsd   %xmm0, (%rbx,%r8)
    
    incq    %r11            # i++
    decq    %r13            # remaining--
    jne     .Lpass2_inner

    # Decrement tsteps
    decq    %r14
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
    .quad   0x3FD5555555555555  # 1.0/3.0

    .section .note.GNU-stack,"",@progbits
