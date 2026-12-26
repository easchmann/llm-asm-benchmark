.section .text
.globl gemm
.type gemm, @function
.align 16
gemm:
    # System V AMD64 ABI:
    # Integer/Pointer args: RDI, RSI, RDX, RCX, R8, R9
    # FP args: XMM0, XMM1, ...
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # Stack args (after return address): [RSP+8] = C, [RSP+16] = A, [RSP+24] = B

    # Save callee-saved registers (RBX, RBP, R12-R15)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (C, A, B)
    # Stack layout after 6 pushes (48 bytes) + return addr (8 bytes):
    # RSP points to saved RBX.
    # Return address at 48(%rsp)
    # Arg 7 (C) at 56(%rsp)
    # Arg 8 (A) at 64(%rsp)
    # Arg 9 (B) at 72(%rsp)
    movq    56(%rsp), %r15     # r15 = C
    movq    64(%rsp), %rbx     # rbx = A
    movq    72(%rsp), %rbp     # rbp = B

    # Move integer args to callee-saved registers
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm4  # ymm4 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm5  # ymm5 = beta (broadcast)

    # Precompute row strides in bytes
    # lda = nk * 8, ldb = nj * 8, ldc = nj * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %r8          # r8 = lda_bytes (A row stride)

    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r9          # r9 = ldb_bytes = ldc_bytes (B/C row stride)

    # Main computation loops:
    # r10 = i (row index), r11 = ni counter
    xorq    %r10, %r10
    movq    %r12, %r11

.loop_i:
    # Calculate C_row = r15 + i * r9
    movq    %r15, %rsi
    imulq   %r9, %r10, %rax
    addq    %rax, %rsi         # rsi = C_row

    # Calculate A_row = rbx + i * r8
    movq    %rbx, %rdi
    imulq   %r8, %r10, %rax
    addq    %rax, %rdi         # rdi = A_row

    # Process columns in chunks of 4 (one YMM vector = 4 doubles)
    movq    %r13, %rcx
    shrq    $2, %rcx           # rcx = nj / 4 (number of chunks)
    testq   %rcx, %rcx
    jz      .remainder_cols

    xorq    %rax, %rax         # rax = j_chunk index

.loop_j_chunk:
    # Calculate pointer to C[i, j_chunk*4]
    # Offset = j_chunk * 4 * 8 = j_chunk * 32
    movq    %rax, %rdx
    salq    $5, %rdx           # rdx = j_chunk * 32
    leaq    (%rsi, %rdx), %rdx # rdx = C_chunk_ptr

    # Load C and multiply by beta
    vmovapd (%rdx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0    # ymm0 = beta * C

    # K-loop
    pushq   %rcx               # Save chunk count
    movq    %r14, %rcx         # rcx = nk counter
    xorq    %rdx, %rdx         # rdx = k index

    # Initialize B_row_ptr for k=0: B + j_chunk*32
    movq    %rax, %r11
    salq    $5, %r11           # r11 = j_chunk * 32
    leaq    (%rbp, %r11), %r11 # r11 = B_row_ptr (k=0)

.loop_k:
    # Load A[i, k] (scalar) and broadcast
    vmovsd  (%rdi, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # ymm1 = A_ik

    # Multiply by alpha
    vmulpd  %ymm4, %ymm1, %ymm1    # ymm1 = alpha * A_ik

    # Load B[k, j_chunk*4] (4 doubles)
    vmovapd (%r11), %ymm2          # ymm2 = B_kj

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Next k
    addq    $1, %rdx
    addq    %r9, %r11              # r11 += ldb_bytes (B row stride)
    decq    %rcx
    jnz     .loop_k

    # Store result to C_chunk_ptr
    movq    %rax, %rdx
    salq    $5, %rdx
    vmovapd %ymm0, (%rsi, %rdx)

    # Next chunk
    popq    %rcx                   # Restore chunk count
    addq    $1, %rax
    decq    %rcx
    jnz     .loop_j_chunk

.remainder_cols:
    # Handle remaining 1, 2, or 3 columns
    movq    %r13, %rax
    andq    $3, %rax               # rax = nj % 4
    testq   %rax, %rax
    jz      .next_row

    # Scalar remainder loop
    # rsi = C_row, rdi = A_row, rbp = B base
    # rcx = remainder count (1..3)
    movq    %rax, %rcx
    # Base column index = (nj/4)*4
    movq    %r13, %rax
    shrq    $2, %rax
    salq    $2, %rax               # rax = base_col

    # Loop over remainder columns
    xorq    %rdx, %rdx             # rdx = column offset (0, 1, 2)

.remainder_loop:
    # C_ptr = rsi + (rax + rdx) * 8
    leaq    (%rsi, %rax, 8), %r8
    leaq    (%r8, %rdx, 8), %r8    # r8 = C[i, col]

    # Load C, multiply by beta (xmm5 holds beta)
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0    # xmm0 = beta * C

    # K-loop scalar with incremental B pointer
    # Setup incremental B pointer for this column (k=0)
    leaq    (%rbp, %rax, 8), %r11
    leaq    (%r11, %rdx, 8), %r11   # r11 = B[k=0, col]
    movq    %r14, %r10              # r10 = nk limit

    xorq    %rax, %rax              # rax = k index

.scalar_k_loop:
    # Load A_ik
    vmovsd  (%rdi, %rax, 8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1     # alpha * A_ik

    # Load B_kj
    vmovsd  (%r11), %xmm2

    # Multiply and accumulate
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Next k
    addq    $1, %rax
    addq    %r9, %r11               # B_ptr += ldb_bytes
    cmpq    %r10, %rax
    jne     .scalar_k_loop

    # Store result
    vmovsd  %xmm0, (%r8)

    # Next remainder column
    # Restore rax (base_col) which was clobbered as k index
    movq    %r13, %rax
    shrq    $2, %rax
    salq    $2, %rax
    addq    $1, %rdx
    decq    %rcx
    jnz     .remainder_loop

.next_row:
    incq    %r10
    decq    %r11
    jnz     .loop_i

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
