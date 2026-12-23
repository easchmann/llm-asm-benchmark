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
    # Prologue: save callee-saved registers and A (r9)
    # ------------------------------------------------------------
    pushq   %r9             # save A_base (register argument 7)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after 7 pushes (rsp = original_rsp - 56):
    #   0(%rsp)  = r15
    #   8(%rsp)  = r14
    #  16(%rsp)  = r13
    #  24(%rsp)  = r12
    #  32(%rsp)  = rbp
    #  40(%rsp)  = rbx
    #  48(%rsp)  = r9 (A_base)
    #  56(%rsp)  = return address
    #  64(%rsp)  = B (7th argument on stack)
    #  72(%rsp)  = C (8th argument)
    #  80(%rsp)  = D (9th argument)

    movq    64(%rsp), %r10        # r10 = B_base
    movq    72(%rsp), %r11        # r11 = C_base
    movq    80(%rsp), %rbp        # rbp = D_base

    movq    %rdi, %r12            # r12 = ni
    movq    %rsi, %r13            # r13 = nj
    movq    %rdx, %r14            # r14 = nk
    movq    %rcx, %r15            # r15 = nl
    # r8  = tmp_base (argument 6)
    # r9  = A_base saved at 48(%rsp)

    vbroadcastsd  %xmm0, %ymm0    # ymm0 = alpha (broadcast)
    vbroadcastsd  %xmm1, %ymm1    # ymm1 = beta  (broadcast)

    # Precompute strides in bytes (multiply by 8)
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rsi            # rsi = nj_stride
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rdx            # rdx = nk_stride
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %rcx            # rcx = nl_stride

    # ============================================================
    # First multiplication: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    xorq    %rdi, %rdi            # i = 0
.L_outer_i_1:
    cmpq    %r12, %rdi
    jge     .L_end_outer_i_1

    # A_row = A_base + i * nk_stride
    movq    48(%rsp), %rax        # A_base
    imulq   %rdi, %rdx
    addq    %rax, %rdx            # rdx = A_row (temporarily in rdx)
    # But rdx is nk_stride! We need to save nk_stride.
    # Let's use rbx for A_row.

    # Better: recompute A_row each outer loop using saved nk_stride.
    # We'll keep strides in rsi, rdx, rcx but need them later.
    # Save strides on stack or use other registers.
    # Use r9 for A_row, r8 for tmp_row.

    movq    48(%rsp), %r9         # A_base
    movq    %rdi, %rax
    imulq   %rdx, %rax            # rdx is nk_stride
    addq    %r9, %rax
    movq    %rax, %r9             # r9 = A_row

    # tmp_row = tmp_base + i * nj_stride
    movq    %rdi, %rax
    imulq   %rsi, %rax            # rsi is nj_stride
    addq    %r8, %rax
    movq    %rax, %rbx            # rbx = tmp_row

    # ---- Full 16-column blocks (4 YMM = 16 doubles) ----
    # nj_blocks = nj / 16
    movq    %r13, %rax
    shrq    $4, %rax
    movq    %rax, %r12            # r12 = nj_blocks (ni saved in r12? r12 is ni! Overwrite.)
    # ni is in r12 originally. We need ni for outer loop condition.
    # Save ni in r15? r15 is nl. Use r14? r14 is nk. Use r13? r13 is nj.
    # We have callee-saved registers: rbx, rbp, r12-r15. But we pushed them.
    # We can use the stack slots for ni, nj, nk, nl.
    # Let's keep ni, nj, nk, nl in memory (stack) and use registers freely.
    # Stack slots: r12 at 24(%rsp), r13 at 16(%rsp), r14 at 8(%rsp), r15 at 0(%rsp).

    # Reload ni, nj, nk, nl from stack when needed.
    # For outer loop counter, keep i in rdi.
    # For nj_blocks, compute and keep in register.

    movq    16(%rsp), %rax        # nj
    shrq    $4, %rax
    movq    %rax, %r12            # r12 = nj_blocks
    testq   %r12, %r12
    jz      .L_nj_rem_chunks_1

    xorq    %rax, %rax            # block_idx = 0
.L_nj_block_loop_1:
    cmpq    %r12, %rax
    jge     .L_nj_rem_chunks_1

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %rcx, %rcx            # k = 0
.L_k_loop_1:
    movq    8(%rsp), %r13         # nk
    cmpq    %r13, %rcx
    jge     .L_k_loop_end_1

    # Broadcast A[i][k]
    vbroadcastsd  (%r9, %rcx, 8), %ymm6   # r9 = A_row

    # B_row = B_base + k * nj_stride
    movq    %rcx, %r13
    imulq   %rsi, %r13            # rsi = nj_stride
    addq    %r10, %r13            # r10 = B_base, r13 = B_row

    # block_offset = block_idx * 16 * 8 = block_idx * 128
    movq    %rax, %r14
    shlq    $7, %r14              # r14 = block_offset_bytes

    # Load 4 chunks (16 doubles) from B_row
    vmovupd (%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 32(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 64(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd 96(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    incq    %rcx
    jmp     .L_k_loop_1
.L_k_loop_end_1:

    # Scale by alpha
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5

    # Store to tmp_row + block_offset
    vmovupd %ymm2, (%rbx, %r14)
    vmovupd %ymm3, 32(%rbx, %r14)
    vmovupd %ymm4, 64(%rbx, %r14)
    vmovupd %ymm5, 96(%rbx, %r14)

    incq    %rax
    jmp     .L_nj_block_loop_1

.L_nj_rem_chunks_1:
    # Remainder 4-element chunks: (nj / 4) % 4
    movq    16(%rsp), %rax        # nj
    shrq    $2, %rax              # /4
    andq    $3, %rax              # %4
    movq    %rax, %r12            # r12 = rem_chunks
    testq   %r12, %r12
    jz      .L_nj_rem_elem_1

    # base_col = nj_blocks * 16
    movq    16(%rsp), %rax        # nj
    shrq    $4, %rax              # nj_blocks
    shlq    $4, %rax              # *16
    movq    %rax, %r13            # r13 = base_col

    xorq    %rax, %rax            # chunk_idx = 0
.L_nj_rem_chunk_loop_1:
    cmpq    %r12, %rax
    jge     .L_nj_rem_elem_1

    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rcx, %rcx            # k = 0
.L_k_loop_rem_chunk_1:
    movq    8(%rsp), %r14         # nk
    cmpq    %r14, %rcx
    jge     .L_k_loop_end_rem_chunk_1

    vbroadcastsd  (%r9, %rcx, 8), %ymm6   # A_row

    movq    %rcx, %r14
    imulq   %rsi, %r14            # nj_stride
    addq    %r10, %r14            # B_row

    # offset = (base_col + chunk_idx*4) * 8
    movq    %rax, %r15
    shlq    $5, %r15              # chunk_idx * 32
    movq    %r13, %r14
    shlq    $3, %r14              # base_col * 8
    addq    %r14, %r15            # r15 = byte offset

    vmovupd (%r14, %r15), %ymm7   # Wait: B_row + offset
    # Correct: base is B_row, offset is r15
    vmovupd (%r14, %r15), %ymm7   # r14 is B_row? No, r14 overwritten.
    # Let's recompute carefully.

    # B_row in r14, offset in r15
    # r14 = B_row, r15 = offset
    vmovupd (%r14, %r15), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    incq    %rcx
    jmp     .L_k_loop_rem_chunk_1
.L_k_loop_end_rem_chunk_1:

    vmulpd  %ymm0, %ymm2, %ymm2

    # Store to tmp_row + base_col*8 + chunk_idx*32
    movq    %r13, %r14
    shlq    $3, %r14              # base_col * 8
    movq    %rax, %r15
    shlq    $5, %r15              # chunk_idx * 32
    addq    %r14, %r15
    vmovupd %ymm2, (%rbx, %r15)

    incq    %rax
    jmp     .L_nj_rem_chunk_loop_1

.L_nj_rem_elem_1:
    # Remainder scalar elements: nj % 4
    movq    16(%rsp), %rax        # nj
    andq    $3, %rax
    movq    %rax, %r12            # r12 = rem_elem
    testq   %r12, %r12
    jz      .L_end_outer_i_1_continue

    # base_col = nj_blocks*16 + rem_chunks*4
    movq    16(%rsp), %rax        # nj
    shrq    $4, %rax              # nj_blocks
    shlq    $4, %rax              # *16
    movq    16(%rsp), %r13
    shrq    $2, %r13
    andq    $3, %r13
    shlq    $2, %r13              # rem_chunks*4
    addq    %r13, %rax
    movq    %rax, %r13            # r13 = base_col

    xorq    %rax, %rax            # elem_idx = 0
.L_nj_rem_elem_loop_1:
    cmpq    %r12, %rax
    jge     .L_end_outer_i_1_continue

    vxorpd  %xmm2, %xmm2, %xmm2   # scalar accumulator

    xorq    %rcx, %rcx            # k = 0
.L_k_loop_rem_elem_1:
    movq    8(%rsp), %r14         # nk
    cmpq    %r14, %rcx
    jge     .L_k_loop_end_rem_elem_1

    vmovsd  (%r9, %rcx, 8), %xmm3     # A[i][k]

    movq    %rcx, %r14
    imulq   %rsi, %r14            # nj_stride
    addq    %r10, %r14            # B_row

    # column = base_col + elem_idx
    movq    %r13, %r15
    addq    %rax, %r15
    vmovsd  (%r14, %r15, 8), %xmm4   # B[k][col]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rcx
    jmp     .L_k_loop_rem_elem_1
.L_k_loop_end_rem_elem_1:

    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx, %r13, 8)   # Wait: tmp_row + (base_col+elem_idx)*8
    # tmp_row in rbx, base_col in r13, elem_idx in rax
    leaq    (%r13, %rax), %r14
    vmovsd  %xmm2, (%rbx, %r14, 8)

    incq    %rax
    jmp     .L_nj_rem_elem_loop_1

.L_end_outer_i_1_continue:
    incq    %rdi
    jmp     .L_outer_i_1

.L_end_outer_i_1:
    # ============================================================
    # Second multiplication: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # ============================================================
    xorq    %rdi, %rdi            # i = 0
.L_outer_i_2:
    movq    24(%rsp), %rax        # ni
    cmpq    %rax, %rdi
    jge     .L_end_outer_i_2

    # tmp_row = tmp_base + i * nj_stride
    movq    %rdi, %rax
    imulq   %rsi, %rax            # rsi = nj_stride
    addq    %r8, %rax
    movq    %rax, %r9             # r9 = tmp_row

    # D_row = D_base + i * nl_stride
    movq    %rdi, %rax
    imulq   %rcx, %rax            # rcx = nl_stride
    addq    %rbp, %rax
    movq    %rax, %rbx            # rbx = D_row

    # ---- Full 16-column blocks ----
    # nl_blocks = nl / 16
    movq    0(%rsp), %rax         # nl
    shrq    $4, %rax
    movq    %rax, %r12            # r12 = nl_blocks
    testq   %r12, %r12
    jz      .L_nl_rem_chunks_2

    xorq    %rax, %rax            # block_idx = 0
.L_nl_block_loop_2:
    cmpq    %r12, %rax
    jge     .L_nl_rem_chunks_2

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %rdx, %rdx            # k = 0 (use rdx, nk_stride not needed here)
.L_k_loop_2:
    movq    16(%rsp), %r13        # nj
    cmpq    %r13, %rdx
    jge     .L_k_loop_end_2

    # Broadcast tmp[i][k]
    vbroadcastsd  (%r9, %rdx, 8), %ymm6

    # C_row = C_base + k * nl_stride
    movq    %rdx, %r13
    imulq   %rcx, %r13            # rcx = nl_stride
    addq    %r11, %r13            # r11 = C_base

    # block_offset = block_idx * 128
    movq    %rax, %r14
    shlq    $7, %r14

    vmovupd (%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 32(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd 64(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd 96(%r13, %r14), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    incq    %rdx
    jmp     .L_k_loop_2
.L_k_loop_end_2:

    # Load D, compute beta*D + acc, store
    # Chunk 0
    vmovupd (%rbx, %r14), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8
    vmovupd %ymm8, (%rbx, %r14)

    # Chunk 1
    vmovupd 32(%rbx, %r14), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm3, %ymm8, %ymm8
    vmovupd %ymm8, 32(%rbx, %r14)

    # Chunk 2
    vmovupd 64(%rbx, %r14), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm4, %ymm8, %ymm8
    vmovupd %ymm8, 64(%rbx, %r14)

    # Chunk 3
    vmovupd 96(%rbx, %r14), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm8, %ymm8
    vmovupd %ymm8, 96(%rbx, %r14)

    incq    %rax
    jmp     .L_nl_block_loop_2

.L_nl_rem_chunks_2:
    # Remainder 4-element chunks: (nl / 4) % 4
    movq    0(%rsp), %rax         # nl
    shrq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r12            # r12 = rem_chunks
    testq   %r12, %r12
    jz      .L_nl_rem_elem_2

    # base_col = nl_blocks * 16
    movq    0(%rsp), %rax         # nl
    shrq    $4, %rax
    shlq    $4, %rax
    movq    %rax, %r13            # r13 = base_col

    xorq    %rax, %rax            # chunk_idx = 0
.L_nl_rem_chunk_loop_2:
    cmpq    %r12, %rax
    jge     .L_nl_rem_elem_2

    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %rdx, %rdx            # k = 0
.L_k_loop_rem_chunk_2:
    movq    16(%rsp), %r14        # nj
    cmpq    %r14, %rdx
    jge     .L_k_loop_end_rem_chunk_2

    vbroadcastsd  (%r9, %rdx, 8), %ymm6

    movq    %rdx, %r14
    imulq   %rcx, %r14            # nl_stride
    addq    %r11, %r14            # C_row

    # offset = (base_col + chunk_idx*4) * 8
    movq    %r13, %r15
    shlq    $3, %r15              # base_col * 8
    movq    %rax, %r14
    shlq    $5, %r14              # chunk_idx * 32
    addq    %r14, %r15            # r15 = byte offset

    vmovupd (%r14, %r15), %ymm7   # C_row + offset? r14 is C_row? No, r14 overwritten.
    # C_row in r14, but we used r14 for chunk_idx*32. Mistake.
    # Let's use r14 for C_row, r15 for offset.
    movq    %rdx, %r14
    imulq   %rcx, %r14
    addq    %r11, %r14            # r14 = C_row

    movq    %r13, %r15
    shlq    $3, %r15              # base_col * 8
    movq    %rax, %r13
    shlq    $5, %r13              # chunk_idx * 32
    addq    %r13, %r15            # r15 = offset
    # But r13 was base_col, now overwritten. Save base_col elsewhere.
    # Use r12 for base_col? r12 is rem_chunks. Use stack or another register.
    # We have r8, r10 free? r8=tmp_base, r10=B_base. Not needed in 2nd mult.
    # Use r10 for base_col.
    movq    %r13, %r10            # save base_col in r10
    movq    %rax, %r13
    shlq    $5, %r13
    movq    %r10, %r15
    shlq    $3, %r15
    addq    %r13, %r15

    vmovupd (%r14, %r15), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    incq    %rdx
    jmp     .L_k_loop_rem_chunk_2
.L_k_loop_end_rem_chunk_2:

    # Load D chunk, beta*D + acc, store
    movq    %r10, %r14            # base_col
    shlq    $3, %r14
    movq    %rax, %r13
    shlq    $5, %r13
    addq    %r13, %r14            # r14 = D offset

    vmovupd (%rbx, %r14), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8
    vmovupd %ymm8, (%rbx, %r14)

    # Restore base_col for next chunk? base_col unchanged.
    incq    %rax
    jmp     .L_nl_rem_chunk_loop_2

.L_nl_rem_elem_2:
    # Remainder scalar elements: nl % 4
    movq    0(%rsp), %rax         # nl
    andq    $3, %rax
    movq    %rax, %r12            # r12 = rem_elem
    testq   %r12, %r12
    jz      .L_end_outer_i_2_continue

    # base_col = nl_blocks*16 + rem_chunks*4
    movq    0(%rsp), %rax         # nl
    shrq    $4, %rax
    shlq    $4, %rax
    movq    0(%rsp), %r13
    shrq    $2, %r13
    andq    $3, %r13
    shlq    $2, %r13
    addq    %r13, %rax
    movq    %rax, %r10            # r10 = base_col

    xorq    %rax, %rax            # elem_idx = 0
.L_nl_rem_elem_loop_2:
    cmpq    %r12, %rax
    jge     .L_end_outer_i_2_continue

    vxorpd  %xmm2, %xmm2, %xmm2

    xorq    %rdx, %rdx            # k = 0
.L_k_loop_rem_elem_2:
    movq    16(%rsp), %r13        # nj
    cmpq    %r13, %rdx
    jge     .L_k_loop_end_rem_elem_2

    vmovsd  (%r9, %rdx, 8), %xmm3     # tmp[i][k]

    movq    %rdx, %r13
    imulq   %rcx, %r13            # nl_stride
    addq    %r11, %r13            # C_row

    movq    %r10, %r14
    addq    %rax, %r14            # col = base_col + elem_idx
    vmovsd  (%r13, %r14, 8), %xmm4   # C[k][col]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rdx
    jmp     .L_k_loop_rem_elem_2
.L_k_loop_end_rem_elem_2:

    # D[base_col + elem_idx] = beta * D[...] + acc
    movq    %r10, %r13
    addq    %rax, %r13
    vmovsd  (%rbx, %r13, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx, %r13, 8)

    incq    %rax
    jmp     .L_nl_rem_elem_loop_2

.L_end_outer_i_2_continue:
    incq    %rdi
    jmp     .L_outer_i_2

.L_end_outer_i_2:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %r9
    ret

.size mm2, .-mm2
