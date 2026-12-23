.text
.global trmv
.type trmv, @function

trmv:
    # Argument registers (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = L (const double*)
    # rdx = x (const double*)
    # rcx = y (double*)

    # Check for n == 0 (though problem states n >= 1)
    testq   %rdi, %rdi
    jle     .Lend

    # Register allocation:
    # rdi = n
    # rsi = base_L
    # rdx = base_x
    # rcx = base_y
    # r8  = stride_bytes (n * 8)
    # r9  = loop counter i
    # r10 = pointer to current row of L
    # rax = temporary (j, offsets)
    # xmm0-xmm7 = accumulators/temporaries

    # Calculate stride in bytes: n * 8
    movq    %rdi, %r8
    shlq    $3, %r8           # r8 = n * 8 (stride_bytes)

    xorq    %r9, %r9          # i = 0

.Louter_loop:
    cmpq    %rdi, %r9
    jge     .Lend

    # Check if we can process 4 rows (i + 3 < n)
    leaq    3(%r9), %rax
    cmpq    %rdi, %rax
    jl      .Lprocess_4_rows

    # Process remaining 1, 2, or 3 rows with scalar code
    jmp     .Lscalar_loop

.Lprocess_4_rows:
    # Compute base pointer for row i: L + i * stride_bytes
    movq    %rsi, %r10
    imulq   %r8, %r9, %rax
    addq    %rax, %r10        # r10 = &L[i][0]

    # Row pointers
    movq    %r10, %r11        # row0 = &L[i][0]
    leaq    (%r10,%r8), %r12  # row1 = &L[i+1][0]
    leaq    (%r12,%r8), %r13  # row2 = &L[i+2][0]
    leaq    (%r13,%r8), %r14  # row3 = &L[i+3][0]

    # Initialize accumulators (xmm registers, low 64 bits used)
    vxorpd  %xmm0, %xmm0, %xmm0  # sum0
    vxorpd  %xmm1, %xmm1, %xmm1  # sum1
    vxorpd  %xmm2, %xmm2, %xmm2  # sum2
    vxorpd  %xmm3, %xmm3, %xmm3  # sum3

    xorq    %rax, %rax        # j = 0

.Linner_vec_loop:
    cmpq    %r9, %rax
    jg      .Linner_vec_done

    # Load x[j] once
    vmovsd  (%rdx,%rax,8), %xmm4

    # Load L[i][j], L[i+1][j], L[i+2][j], L[i+3][j]
    vmovsd  (%r11,%rax,8), %xmm5
    vmovsd  (%r12,%rax,8), %xmm6
    vmovsd  (%r13,%rax,8), %xmm7
    vmovsd  (%r14,%rax,8), %xmm8

    # Multiply and accumulate
    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8

    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3

    addq    $1, %rax
    jmp     .Linner_vec_loop

.Linner_vec_done:
    # Store results
    vmovsd  %xmm0, (%rcx,%r9,8)
    vmovsd  %xmm1, 8(%rcx,%r9,8)
    vmovsd  %xmm2, 16(%rcx,%r9,8)
    vmovsd  %xmm3, 24(%rcx,%r9,8)

    addq    $4, %r9
    jmp     .Louter_loop

.Lscalar_loop:
    cmpq    %rdi, %r9
    jge     .Lend

    # Scalar computation for row i
    movq    %rsi, %r10
    imulq   %r8, %r9, %rax
    addq    %rax, %r10        # r10 = &L[i][0]

    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorq    %rax, %rax        # j = 0

.Lscalar_inner:
    cmpq    %r9, %rax
    jg      .Lscalar_inner_done

    vmovsd  (%rdx,%rax,8), %xmm1     # x[j]
    vmovsd  (%r10,%rax,8), %xmm2     # L[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $1, %rax
    jmp     .Lscalar_inner

.Lscalar_inner_done:
    vmovsd  %xmm0, (%rcx,%r9,8)
    addq    $1, %r9
    jmp     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size trmv, .-trmv
