.text
.globl trmm
.type trmm, @function
trmm:
    .cfi_startproc
    # Prologue: save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    # Register assignment per plan
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    movq    %rdi, %rbx            # rbx = m
    movq    %rsi, %r12            # r12 = n
    movq    %rcx, %r15            # r15 = A
    # r8 = B (already in place)

    # Precompute strides
    leaq    (,%r12,8), %r13       # r13 = stride_B = n * 8
    leaq    (,%rbx,8), %r14       # r14 = stride_A = m * 8

    # n_chunks_2 = (n / 2) * 2  (largest multiple of 2 <= n)
    movq    %r12, %r9
    andq    $-2, %r9              # r9 = n_chunks_2

    # Broadcast alpha to xmm15 (two copies)
    movsd   %xmm0, %xmm15
    shufpd  $0, %xmm15, %xmm15    # xmm15 = {alpha, alpha}

    # Outer loop initialization
    xorq    %rdi, %rdi            # i = 0
    movq    %r8, %rdx             # current_row_B_i = B

.Louter_loop:
    cmpq    %rbx, %rdi
    jge     .Louter_end

    # i_stride_A = i * stride_A
    imulq   %r14, %rdi, %r10      # r10 = i * stride_A

    # Vectorized chunk loop (2 doubles per iteration)
    xorq    %r11, %r11            # j = 0 (column index for chunks)
    testq   %r9, %r9
    jz      .Lremainder_loop

.Lchunk_loop:
    # Load accumulator for B[i][j .. j+1]
    movupd  (%rdx,%r11,8), %xmm0

    # Initialize k-loop pointers for k = i+1
    leaq    1(%rdi), %rsi         # rsi = k = i+1
    # current_A_ptr = A + (i+1)*stride_A + i*8
    leaq    (%r15,%r10), %rcx     # rcx = A + i*stride_A
    addq    %r14, %rcx            # rcx += stride_A  -> A + (i+1)*stride_A
    leaq    (%rcx,%rdi,8), %rcx   # rcx += i*8       -> A[k*m + i] for k=i+1

    # current_B_k_ptr = B + (i+1)*stride_B + j*8
    leaq    (%rdx,%r13), %rax     # rax = rdx + stride_B = B + (i+1)*stride_B
    leaq    (%rax,%r11,8), %rax   # rax += j*8

.Lk_loop:
    cmpq    %rbx, %rsi
    jge     .Lk_loop_end

    # Load A[k*m + i] (scalar) and broadcast to xmm1
    movsd   (%rcx), %xmm1
    shufpd  $0, %xmm1, %xmm1      # xmm1 = {A_ki, A_ki}

    # Load B[k] chunk (2 doubles)
    movupd  (%rax), %xmm2

    # Multiply-add: xmm0 += xmm1 * xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    # Advance pointers
    addq    %r14, %rcx            # next row of A
    addq    %r13, %rax            # next row of B
    incq    %rsi                  # k++
    jmp     .Lk_loop

.Lk_loop_end:
    # Scale by alpha
    mulpd   %xmm15, %xmm0

    # Store result
    movupd  %xmm0, (%rdx,%r11,8)

    # Next chunk: j += 2
    addq    $2, %r11
    cmpq    %r9, %r11
    jl      .Lchunk_loop

.Lremainder_loop:
    # r11 already holds j = n_chunks_2 (or 0 if no vector loop)
    leaq    (,%rdi,8), %r10       # r10 = i*8 (reuse r10)

    cmpq    %r12, %r11
    jge     .Louter_advance

.Lremainder_col_loop:
    # Load B[i][j]
    movsd   (%rdx,%r11,8), %xmm1

    # Inner scalar k-loop
    leaq    1(%rdi), %rcx         # k = i+1
.Lscalar_k_loop:
    cmpq    %rbx, %rcx
    jge     .Lscalar_k_loop_end

    # Load A[k*m + i]
    imulq   %r14, %rcx, %rax      # rax = k * stride_A
    addq    %r15, %rax            # + A
    addq    %r10, %rax            # + i*8
    movsd   (%rax), %xmm2         # xmm2 = A[k*m + i]

    # Load B[k][j]
    imulq   %r13, %rcx, %rax      # rax = k * stride_B
    addq    %r8, %rax             # + B
    leaq    (%rax,%r11,8), %rax   # + j*8
    movsd   (%rax), %xmm3         # xmm3 = B[k][j]

    # Accumulate
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rcx
    jmp     .Lscalar_k_loop

.Lscalar_k_loop_end:
    # Scale by alpha and store
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r11,8)

    incq    %r11
    cmpq    %r12, %r11
    jl      .Lremainder_col_loop

.Louter_advance:
    addq    %r13, %rdx            # current_row_B_i += stride_B
    incq    %rdi                  # i++
    jmp     .Louter_loop

.Louter_end:
    # Epilogue: restore callee-saved registers
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc

.size trmm, .-trmm
