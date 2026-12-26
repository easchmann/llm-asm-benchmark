.text
.globl trmm
.p2align 4
trmm:
    # System V AMD64 ABI:
    # RDI = m (long)
    # RSI = n (long)
    # XMM0 = alpha (double)
    # RDX = A (const double *)
    # RCX = B (double *)

    # Prologue: Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register Assignment:
    # R12 = m
    # R13 = n
    # R14 = A (base)
    # R15 = B (base)
    # RBX = m_stride (m * 8)
    # RBP = n_stride (n * 8)
    # RAX = i (outer loop index)
    # R8  = k (inner loop index)
    # R9, R10, R11 = temporaries for address calculation
    # YMM0 = alpha_vec (broadcast alpha)
    # YMM1-YMM4 = accumulators for B[i] tile (16 doubles)
    # YMM5 = broadcast A[k][i]
    # YMM6-YMM9 = B[k] tile loads

    movq    %rdi, %r12          # R12 = m
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B

    # Compute strides: m*8, n*8
    movq    %r12, %rbx
    shlq    $3, %rbx            # RBX = m_stride = m * 8
    movq    %r13, %rbp
    shlq    $3, %rbp            # RBP = n_stride = n * 8

    # Broadcast alpha to YMM0 (4 doubles)
    vbroadcastsd %xmm0, %ymm0   # YMM0 = [alpha, alpha, alpha, alpha]

    xorq    %rax, %rax          # RAX = i = 0

.L_i_loop:
    cmpq    %r12, %rax          # if (i >= m) exit
    jge     .L_i_done

    # Base address of B[i] (row i)
    imulq   %rbp, %rax, %rdx    # RDX = i * n_stride
    addq    %r15, %rdx          # RDX = &B[i][0]

    # Base address of A column i (A[0][i])
    leaq    (%r14,%rax,8), %rcx # RCX = &A[0][i]

    # Column loop (j) in tiles of 16 (4 YMM registers = 16 doubles)
    movq    %r13, %rsi          # RSI = n_remaining
    xorq    %rdi, %rdi          # RDI = j_offset (column index)

.L_j_tile_loop:
    cmpq    $16, %rsi
    jl      .L_j_scalar_tail

    # Load B[i][j..j+15] into YMM1-YMM4
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd 32(%rdx,%rdi,8), %ymm2
    vmovupd 64(%rdx,%rdi,8), %ymm3
    vmovupd 96(%rdx,%rdi,8), %ymm4

    # Inner loop k = i+1 .. m-1
    leaq    1(%rax), %r8        # R8 = k = i+1
    leaq    (%rcx,%rbx), %rcx   # RCX = &A[i+1][i] (first sub-diagonal element)

.L_k_loop:
    cmpq    %r12, %r8           # if (k >= m) done
    jge     .L_k_done

    # Broadcast A[k][i] (scalar at RCX) to YMM5
    vmovsd  (%rcx), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Load B[k][j..j+15] into YMM6-YMM9
    # B[k] base = B + k * n_stride
    imulq   %rbp, %r8, %r9      # R9 = k * n_stride
    addq    %r15, %r9           # R9 = &B[k][0]
    vmovupd (%r9,%rdi,8), %ymm6
    vmovupd 32(%r9,%rdi,8), %ymm7
    vmovupd 64(%r9,%rdi,8), %ymm8
    vmovupd 96(%r9,%rdi,8), %ymm9

    # Accumulate: YMM1-4 += YMM5 * YMM6-9
    vfmadd231pd %ymm6, %ymm5, %ymm1
    vfmadd231pd %ymm7, %ymm5, %ymm2
    vfmadd231pd %ymm8, %ymm5, %ymm3
    vfmadd231pd %ymm9, %ymm5, %ymm4

    # Next k
    addq    $1, %r8
    addq    %rbx, %rcx          # RCX += m_stride (next row in A column i)
    jmp     .L_k_loop

.L_k_done:
    # Scale accumulators by alpha and store to B[i]
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1, (%rdx,%rdi,8)
    vmovupd %ymm2, 32(%rdx,%rdi,8)
    vmovupd %ymm3, 64(%rdx,%rdi,8)
    vmovupd %ymm4, 96(%rdx,%rdi,8)

    # Next tile j
    addq    $16, %rdi
    subq    $16, %rsi
    jmp     .L_j_tile_loop

.L_j_scalar_tail:
    # Scalar tail for remaining columns (0-15)
    testq   %rsi, %rsi
    jz      .L_i_next

    movq    %rsi, %rcx          # RCX = tail count
    # RDI = current j_offset

.L_tail_j_loop:
    # Load B[i][j] scalar
    vmovsd  (%rdx,%rdi,8), %xmm1

    # Inner loop k = i+1 .. m-1 for this column j
    leaq    1(%rax), %r8        # R8 = k = i+1
    leaq    (%r14,%rax,8), %r9  # R9 = &A[0][i]
    addq    %rbx, %r9           # R9 = &A[i+1][i]

.L_tail_k_loop:
    cmpq    %r12, %r8
    jge     .L_tail_k_done

    # Load A[k][i]
    vmovsd  (%r9), %xmm2
    # Load B[k][j]
    imulq   %rbp, %r8, %r10
    addq    %r15, %r10
    vmovsd  (%r10,%rdi,8), %xmm3

    # FMA scalar: xmm1 += xmm2 * xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1

    addq    $1, %r8
    addq    %rbx, %r9
    jmp     .L_tail_k_loop

.L_tail_k_done:
    # Scale by alpha
    vmulsd  %xmm0, %xmm1, %xmm1
    # Store
    vmovsd  %xmm1, (%rdx,%rdi,8)

    addq    $1, %rdi
    subq    $1, %rcx
    jnz     .L_tail_j_loop

.L_i_next:
    addq    $1, %rax
    jmp     .L_i_loop

.L_i_done:
    # Epilogue: Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

