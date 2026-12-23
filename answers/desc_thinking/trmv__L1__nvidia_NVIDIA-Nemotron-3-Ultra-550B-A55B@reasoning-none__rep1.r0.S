.text
.global trmv
.type trmv, @function

trmv:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Argument registers (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = L (const double*)
    # rdx = x (const double*)
    # rcx = y (double*)

    # Check for n == 0 (though problem states n >= 1)
    testq   %rdi, %rdi
    jle     .Lend

    # Register allocation:
    # rdi = n (remaining rows to process in current block)
    # rsi = base_L
    # rdx = base_x
    # rcx = base_y
    # r8  = stride_bytes (n * 8)
    # r9  = loop counter i
    # r10 = pointer to current row of L
    # r11 = pointer to x vector
    # rax, rbx = temporary
    # xmm0-xmm7 = accumulators (ymm0-ymm3 for AVX2)

    # Calculate stride in bytes: n * 8
    movq    %rdi, %r8         # r8 = n
    shlq    $3, %r8           # r8 = n * 8 (stride_bytes)

    xorq    %r9, %r9          # i = 0

.Louter_loop:
    cmpq    %rdi, %r9         # if i >= n, exit
    jge     .Lend

    # Check if we can process 4 rows (i + 3 < n)
    leaq    3(%r9), %rax      # rax = i + 3
    cmpq    %rdi, %rax        # compare i+3 with n
    jl      .Lprocess_4_rows  # if i+3 < n, process 4 rows

    # Process remaining 1, 2, or 3 rows with scalar code
    jmp     .Lscalar_loop

.Lprocess_4_rows:
    # Compute pointers for 4 rows
    # row i:   L + i * stride_bytes
    # row i+1: L + (i+1) * stride_bytes
    # row i+2: L + (i+2) * stride_bytes
    # row i+3: L + (i+3) * stride_bytes

    movq    %rsi, %r10        # r10 = base_L
    imulq   %r8, %r9, %rax    # rax = i * stride_bytes
    addq    %rax, %r10        # r10 = &L[i][0]

    # Load row pointers into registers
    movq    %r10, %r11        # row0 = &L[i][0]
    leaq    (%r10,%r8), %r12  # row1 = &L[i+1][0]
    leaq    (%r12,%r8), %r13  # row2 = &L[i+2][0]
    leaq    (%r13,%r8), %r14  # row3 = &L[i+3][0]

    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0  # sum0
    vxorpd  %ymm1, %ymm1, %ymm1  # sum1
    vxorpd  %ymm2, %ymm2, %ymm2  # sum2
    vxorpd  %ymm3, %ymm3, %ymm3  # sum3

    xorq    %rax, %rax        # j = 0

.Linner_vec_loop:
    cmpq    %r9, %rax         # if j > i, break (j <= i)
    jg      .Linner_vec_done

    # Load x[j] once and broadcast to all lanes
    vmovsd  (%rdx,%rax,8), %xmm4     # load x[j]
    vbroadcastsd %xmm4, %ymm4        # broadcast to ymm4

    # Load L[i][j], L[i+1][j], L[i+2][j], L[i+3][j]
    vmovsd  (%r11,%rax,8), %xmm5     # L[i][j]
    vmovsd  (%r12,%rax,8), %xmm6     # L[i+1][j]
    vmovsd  (%r13,%rax,8), %xmm7     # L[i+2][j]
    vmovsd  (%r14,%rax,8), %xmm8     # L[i+3][j]

    # Broadcast each to ymm registers
    vbroadcastsd %xmm5, %ymm5
    vbroadcastsd %xmm6, %ymm6
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm8, %ymm8

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8

    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3

    addq    $4, %rax          # j += 4
    jmp     .Linner_vec_loop

.Linner_vec_done:
    # Horizontal sum of each ymm register
    # ymm0 -> sum0, ymm1 -> sum1, ymm2 -> sum2, ymm3 -> sum3
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3

    # Extract low 64 bits (the sum is in the low lane after hadd)
    vmovsd  %xmm0, (%rcx,%r9,8)         # y[i]
    vmovsd  %xmm1, 8(%rcx,%r9,8)        # y[i+1]
    vmovsd  %xmm2, 16(%rcx,%r9,8)       # y[i+2]
    vmovsd  %xmm3, 24(%rcx,%r9,8)       # y[i+3]

    addq    $4, %r9           # i += 4
    jmp     .Louter_loop

.Lscalar_loop:
    cmpq    %rdi, %r9         # if i >= n, exit
    jge     .Lend

    # Scalar computation for row i
    movq    %rsi, %r10        # r10 = base_L
    imulq   %r8, %r9, %rax    # rax = i * stride_bytes
    addq    %rax, %r10        # r10 = &L[i][0]

    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorq    %rax, %rax        # j = 0

.Lscalar_inner:
    cmpq    %r9, %rax         # if j > i, break
    jg      .Lscalar_inner_done

    vmovsd  (%rdx,%rax,8), %xmm1     # x[j]
    vmovsd  (%r10,%rax,8), %xmm2     # L[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $1, %rax
    jmp     .Lscalar_inner

.Lscalar_inner_done:
    vmovsd  %xmm0, (%rcx,%r9,8)  # y[i] = sum
    addq    $1, %r9
    jmp     .Lscalar_loop

.Lend:
    # Function epilogue
    vzeroupper
    popq    %rbp
    ret

.size trmv, .-trmv
