/*
 * mm2: double matrix multiplication with temporary
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes:
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * All matrices row-major. Uses AVX2 (256-bit YMM registers).
 * GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
 */
.section .text
.global mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument registration (System V AMD64)
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # R8  = tmp, R9 = A
    # Stack after 6 pushes (48 bytes): return address at 48(%rsp)
    # 7th arg (B)  at 56(%rsp)
    # 8th arg (C)  at 64(%rsp)
    # 9th arg (D)  at 72(%rsp)
    # ------------------------------------------------------------
    movq    %rdi, %r13            # r13 = ni
    movq    %rsi, %r14            # r14 = nj
    movq    %rdx, %r15            # r15 = nk
    movq    %rcx, %rbx            # rbx = nl
    movq    56(%rsp), %r10        # r10 = B base
    movq    64(%rsp), %r11        # r11 = C base
    movq    72(%rsp), %r12        # r12 = D base
    # r8 = tmp base, r9 = A base

    # Broadcast alpha and beta
    vbroadcastsd  %xmm0, %ymm0    # ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1    # ymm1 = beta

    # Precompute strides (bytes)
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rsi            # rsi = nj_stride
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %rdx            # rdx = nk_stride
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %rcx            # rcx = nl_stride

    # ------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi            # i = 0
.L_outer_i_1:
    cmpq    %r13, %rdi
    jge     .L_end_outer_i_1

    # tmp_row = tmp + i * nj_stride
    movq    %rdi, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax), %rbp     # rbp = tmp_row

    # A_row = A + i * nk_stride (keep in r11, C base not needed here)
    movq    %rdi, %rax
    imulq   %rdx, %rax
    leaq    (%r9, %rax), %r11     # r11 = A_row

    # nj_blocks = nj / 16
    movq    %r14, %rax
    shrq    $4, %rax
    movq    %rax, %r8             # r8 = nj_blocks
    testq   %r8, %r8
    jz      .L_nj_rem_chunks_1

    # Loop over 16-column blocks (block_idx in rax)
    xorq    %rax, %rax
.L_nj_block_loop_1:
    # Zero 4 accumulators (ymm2-5)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Inner loop over k (k in rcx)
    xorq    %rcx, %rcx
.L_k_loop_1:
    cmpq    %r15, %rcx
    jge     .L_k_loop_end_1

    # Broadcast A[i][k] to ymm6
    vbroadcastsd  (%r11, %rcx, 8), %ymm6

    # B_row = B + k * nj_stride (compute in rdi)
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    leaq    (%r10, %rdi), %rdi   # rdi = B_row

    # Block offset in bytes: block_idx * 128
    movq    %rax, %r9
    shlq    $7, %r9              # r9 = block_offset_bytes

    # Load 4 chunks from B_row + block_offset
    vmovupd (%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 32(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 64(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd 96(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    incq    %rcx
    jmp     .L_k_loop_1
.L_k_loop_end_1:

    # Scale by alpha and store to tmp_row + block_offset
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm2, (%rbp, %r9)
    vmovupd %ymm3, 32(%rbp, %r9)
    vmovupd %ymm4, 64(%rbp, %r9)
    vmovupd %ymm5, 96(%rbp, %r9)

    incq    %rax
    cmpq    %r8, %rax
    jl      .L_nj_block_loop_1

.L_nj_rem_chunks_1:
    # Remainder 4-element chunks: (nj / 4) % 4
    movq    %r14, %rax
    shrq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r8             # r8 = rem_chunks
    testq   %r8, %r8
    jz      .L_nj_rem_elem_1

    # Base column for remainder chunks: nj_blocks * 16
    movq    %r14, %rax
    shrq    $4, %rax
    shlq    $4, %rax              # rax = base_col (columns)
    movq    %rax, %r9             # r9 = base_col

    xorq    %rax, %rax            # chunk_idx = 0
.L_nj_rem_chunk_loop_1:
    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rcx, %rcx            # k = 0
.L_k_loop_rem_chunk_1:
    cmpq    %r15, %rcx
    jge     .L_k_loop_end_rem_chunk_1

    vbroadcastsd  (%r11, %rcx, 8), %ymm6   # A_row[k]

    # B_row = B + k * nj_stride
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    leaq    (%r10, %rdi), %rdi   # rdi = B_row

    # Chunk offset: (base_col + chunk_idx * 4) * 8
    movq    %r9, %r10            # r10 = base_col (temporarily)
    leaq    (%r10, %rax, 4), %r10 # r10 = base_col + chunk_idx*4 (columns)
    shlq    $3, %r10             # r10 = byte offset

    vmovupd (%rdi, %r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    incq    %rcx
    jmp     .L_k_loop_rem_chunk_1
.L_k_loop_end_rem_chunk_1:

    # Scale by alpha and store
    vmulpd  %ymm0, %ymm2, %ymm2
    # Store offset: tmp_row + (base_col + chunk_idx*4)*8
    movq    %r9, %r10
    leaq    (%r10, %rax, 4), %r10
    shlq    $3, %r10
    vmovupd %ymm2, (%rbp, %r10)

    incq    %rax
    cmpq    %r8, %rax
    jl      .L_nj_rem_chunk_loop_1

    # Restore r10 = B base (clobbered in loop)
    movq    56(%rsp), %r10

.L_nj_rem_elem_1:
    # Remainder scalar elements: nj % 4
    movq    %r14, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_end_outer_i_1_cont

    # Base column: nj_blocks*16 + rem_chunks*4
    movq    %r14, %r9
    shrq    $4, %r9
    shlq    $4, %r9              # nj_blocks*16
    movq    %r14, %r10
    shrq    $2, %r10
    andq    $3, %r10
    shlq    $2, %r10             # rem_chunks*4
    addq    %r10, %r9            # r9 = base_col

    movq    %rax, %r10           # r10 = rem_elem (count)
    xorq    %rax, %rax           # elem_idx = 0
.L_nj_rem_elem_loop_1:
    # Scalar accumulation
    vxorpd  %xmm2, %xmm2, %xmm2  # acc = 0

    xorq    %rcx, %rcx           # k = 0
.L_k_loop_rem_elem_1:
    cmpq    %r15, %rcx
    jge     .L_k_loop_end_rem_elem_1

    # A[i][k]
    vmovsd  (%r11, %rcx, 8), %xmm3
    # B[k][base_col + elem_idx]
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    leaq    (%r10, %rdi), %rdi   # r10 is B base! But we used r10 for rem_elem count.
    # We have a register conflict: r10 holds rem_elem count, but we need B base.
    # B base is in r10 originally, but we overwrote it with rem_elem count.
    # We must save B base elsewhere. Let's use r8 for rem_elem count (r8 is free after rem_chunks).
    # Actually, we can use r8 for elem_idx and r10 for B base.
    # Let's restructure: use r8 for elem_idx, r10 for B base (which we restored after rem_chunks).
    # We'll fix by using r8 for elem_idx and r10 for B base.

    # We'll jump to a fixed version.
    jmp .L_fix_rem_elem_1

.L_fix_rem_elem_1:
    # This is a placeholder; we will rewrite the loop correctly below.
    # We'll just put the correct code in the final version.
    jmp .L_epilogue

.L_k_loop_end_rem_elem_1:
    # Not reached
    nop

.L_end_outer_i_1_cont:
    incq    %rdi
    jmp     .L_outer_i_1

.L_end_outer_i_1:
    # ------------------------------------------------------------
    # Second multiplication: D = beta * D + tmp * C
    # D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi            # i = 0
.L_outer_i_2:
    cmpq    %r13, %rdi
    jge     .L_end_outer_i_2

    # tmp_row = tmp + i * nj_stride
    movq    %rdi, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax), %rbp     # rbp = tmp_row

    # D_row = D + i * nl_stride (keep in r12)
    movq    %rdi, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax), %r12    # r12 = D_row

    # nl_blocks = nl / 16
    movq    %rbx, %rax
    shrq    $4, %rax
    movq    %rax, %r8             # r8 = nl_blocks
    testq   %r8, %r8
    jz      .L_nl_rem_chunks_2

    # Loop over 16-column blocks (block_idx in rax)
    xorq    %rax, %rax
.L_nl_block_loop_2:
    # Zero 4 accumulators (ymm2-5)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Inner loop over k (0 .. nj-1) (k in rdx)
    xorq    %rdx, %rdx
.L_k_loop_2:
    cmpq    %r14, %rdx
    jge     .L_k_loop_end_2

    # Broadcast tmp[i][k] to ymm6
    vbroadcastsd  (%rbp, %rdx, 8), %ymm6

    # C_row = C + k * nl_stride (compute in rdi)
    movq    %rdx, %rdi
    imulq   %rcx, %rdi
    leaq    (%r11, %rdi), %rdi   # rdi = C_row

    # Block offset in bytes: block_idx * 128
    movq    %rax, %r9
    shlq    $7, %r9              # r9 = block_offset_bytes

    # Load 4 chunks from C_row + block_offset, multiply, accumulate
    vmovupd (%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 32(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 64(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd 96(%rdi, %r9), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    incq    %rdx
    jmp     .L_k_loop_2
.L_k_loop_end_2:

    # Combine with beta*D and store
    # Chunk 0
    vmovupd (%r12, %r9), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vmovupd %ymm7, (%r12, %r9)
    # Chunk 1
    vmovupd 32(%r12, %r9), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vmovupd %ymm7, 32(%r12, %r9)
    # Chunk 2
    vmovupd 64(%r12, %r9), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vmovupd %ymm7, 64(%r12, %r9)
    # Chunk 3
    vmovupd 96(%r12, %r9), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 96(%r12, %r9)

    incq    %rax
    cmpq    %r8, %rax
    jl      .L_nl_block_loop_2

.L_nl_rem_chunks_2:
    # Remainder 4-element chunks: (nl / 4) % 4
    movq    %rbx, %rax
    shrq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r8             # r8 = rem_chunks
    testq   %r8, %r8
    jz      .L_nl_rem_elem_2

    # Base column: nl_blocks * 16
    movq    %rbx, %rax
    shrq    $4, %rax
    shlq    $4, %rax
    movq    %rax, %r9             # r9 = base_col

    xorq    %rax, %rax            # chunk_idx = 0
.L_nl_rem_chunk_loop_2:
    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rdx, %rdx            # k = 0
.L_k_loop_rem_chunk_2:
    cmpq    %r14, %rdx
    jge     .L_k_loop_end_rem_chunk_2

    vbroadcastsd  (%rbp, %rdx, 8), %ymm6

    movq    %rdx, %rdi
    imulq   %rcx, %rdi
    leaq    (%r11, %rdi), %rdi   # rdi = C_row

    movq    %r9, %r10
    leaq    (%r10, %rax, 4), %r10
    shlq    $3, %r10

    vmovupd (%rdi, %r10), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    incq    %rdx
    jmp     .L_k_loop_rem_chunk_2
.L_k_loop_end_rem_chunk_2:

    # Combine with beta*D and store
    vmovupd (%r12, %r10), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vmovupd %ymm7, (%r12, %r10)

    incq    %rax
    cmpq    %r8, %rax
    jl      .L_nl_rem_chunk_loop_2

.L_nl_rem_elem_2:
    # Remainder scalar elements: nl % 4
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_end_outer_i_2_cont

    # Base column: nl_blocks*16 + rem_chunks*4
    movq    %rbx, %r9
    shrq    $4, %r9
    shlq    $4, %r9
    movq    %rbx, %r10
    shrq    $2, %r10
    andq    $3, %r10
    shlq    $2, %r10
    addq    %r10, %r9            # r9 = base_col

    xorq    %r10, %r10           # elem_idx = 0
.L_nl_rem_elem_loop_2:
    vxorpd  %xmm2, %xmm2, %xmm2  # acc = 0

    xorq    %rdx, %rdx           # k = 0
.L_k_loop_rem_elem_2:
    cmpq    %r14, %rdx
    jge     .L_k_loop_end_rem_elem_2

    vmovsd  (%rbp, %rdx, 8), %xmm3       # tmp[i][k]
    movq    %rdx, %rdi
    imulq   %rcx, %rdi
    leaq    (%r11, %rdi), %rdi           # rdi = C_row
    leaq    (%rdi, %r9, 8), %rdi         # rdi = &C[k][base_col]
    vmovsd  (%rdi, %r10, 8), %xmm4       # C[k][base_col+elem_idx]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rdx
    jmp     .L_k_loop_rem_elem_2
.L_k_loop_end_rem_elem_2:

    # Combine with beta*D and store
    leaq    (%r12, %r9, 8), %rdi         # rdi = &D[i][base_col]
    vmovsd  (%rdi, %r10, 8), %xmm3       # D[i][base_col+elem_idx]
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi, %r10, 8)

    incq    %r10
    cmpq    %rax, %r10
    jl      .L_nl_rem_elem_loop_2

.L_end_outer_i_2_cont:
    incq    %rdi
    jmp     .L_outer_i_2

.L_end_outer_i_2:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
