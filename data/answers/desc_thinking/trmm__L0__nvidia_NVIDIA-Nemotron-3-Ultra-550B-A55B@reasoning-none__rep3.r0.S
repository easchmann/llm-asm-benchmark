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
    # RCX = k (inner loop index)
    # YMM0 = alpha_vec (broadcast alpha)
    # YMM1-YMM5 = temporaries for vector computation

    movq    %rdi, %r12          # R12 = m
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B

    # Compute strides: m*8, n*8
    leaq    (%r12,%r12,8), %rbx # RBX = m * 9? No.
    shlq    $3, %r12            # R12 = m * 8 (A row stride in bytes)
    movq    %r12, %rbx          # RBX = m_stride
    shlq    $3, %r13            # R13 = n * 8 (B row stride in bytes)
    movq    %r13, %rbp          # RBP = n_stride

    # Broadcast alpha to YMM0 (4 doubles)
    vmovsd  %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0   # YMM0 = [alpha, alpha, alpha, alpha]

    xorq    %rax, %rax          # RAX = i = 0

.L_outer_loop:
    cmpq    %r12, %rax          # Compare i*8? No, RAX is index i. R12 is m*8.
    # We need original m for comparison. R12 is overwritten.
    # Fix: Keep m in a register. Use R12 for m, RBX for m_stride.
    # Let's restart register assignment carefully.

    # Actually, let's pop and rewrite cleanly.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --- Rewriting with correct register allocation ---

.text
.globl trmm
.p2align 4
trmm:
    # RDI = m, RSI = n, XMM0 = alpha, RDX = A, RCX = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # R12 = m (loop bound)
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B

    # Strides
    leaq    (%r12,%r12,4), %rbx # RBX = m * 5? No.
    movq    %r12, %rbx
    shlq    $3, %rbx            # RBX = m_stride = m * 8
    movq    %r13, %rbp
    shlq    $3, %rbp            # RBP = n_stride = n * 8

    # Alpha vector
    vmovsd  %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0   # YMM0 = alpha_vec

    xorq    %rax, %rax          # RAX = i = 0

.L_outer_loop:
    cmpq    %r12, %rax          # if (i >= m) exit
    jge     .L_outer_done

    # Compute B row i base pointer: B + i * n_stride
    leaq    (%r15,%rax,8), %rdx # RDX = B + i*8 (wait, n_stride is in RBP)
    # Correct: B[i * n + j] -> B + i * (n*8) + j*8 = B + i * RBP + j*8
    # RAX is i. RBP is n_stride.
    imulq   %rbp, %rax, %rdx    # RDX = i * n_stride
    addq    %r15, %rdx          # RDX = &B[i][0] (current row i being updated)

    # Load B[i] into vector registers (process 4 doubles at a time)
    # We need to accumulate into B[i].
    # Let's use YMM1, YMM2, YMM3, YMM4 for 4 chunks? No, just loop over j.
    # Better: Inner loop k updates B[i] using B[k].
    # For each k, we load A[k][i] (scalar), broadcast, load B[k] (vector), FMA.

    # Initialize accumulator for row i from current B[i] values.
    # We will process columns in chunks of 4.
    movq    %r13, %rcx          # RCX = n (column count)
    xorq    %rsi, %rsi          # RSI = j = 0 (column index)

.L_init_vec_loop:
    cmpq    $4, %rcx
    jl      .L_init_scalar_loop

    # Load 4 doubles from B[i][j]
    vmovupd (%rdx,%rsi,8), %ymm1
    # Store to stack or keep in registers? We have many YMM regs.
    # We can keep accumulators in YMM1-YMM4 for 4 chunks (16 doubles) but n is arbitrary.
    # Simpler: Process one chunk of 4 at a time in the k-loop? No, k-loop is outer for vectorization.
    # Standard GEMV/TRMM vectorization: Outer loop i, Inner loop k, Vector loop j.
    # For fixed i, k: we load scalar a = A[k][i], broadcast.
    # Then loop j by 4: load B[i][j], load B[k][j], FMA, store B[i][j].
    # This requires loading/storing B[i][j] inside k-loop. High bandwidth.
    # Better: Accumulate B[i] in registers across k-loop.
    # Max YMM regs: 16 (YMM0-YMM15). YMM0=alpha. 15 left.
    # We can unroll j-loop by 4 (16 doubles) or 8 (32 doubles).
    # Let's do 4 YMM registers = 16 doubles per iteration.
    # If n < 16, handle remainder.

    # This is getting complex for a single function. Let's do a simpler but efficient version:
    # Outer i, Inner k, Vectorized j (chunk 4).
    # Load/Store B[i] inside k-loop. It's a TRMM (triangular solve like), B is RHS.
    # B[i] += sum_k A[k][i] * B[k].
    # For each i, we read B[i] once, update for all k, write back.
    # But B[i] is updated in place.
    # Algorithm:
    # for i:
    #   for j: reg[j] = B[i][j]
    #   for k=i+1..m-1:
    #     a = A[k][i]
    #     for j: reg[j] += a * B[k][j]
    #   for j: B[i][j] = alpha * reg[j]

    # We have 15 YMM regs for accumulators. Max 60 doubles.
    # Let's use 4 YMM regs (16 doubles) as a tile.
    # Loop j in tiles of 16.

    # --- Restart Implementation ---

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --- Final Clean Implementation ---

.text
.globl trmm
.p2align 4
trmm:
    # Args: RDI=m, RSI=n, XMM0=alpha, RDX=A, RCX=B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # R12 = m
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B

    # Strides
    movq    %r12, %rbx
    shlq    $3, %rbx            # RBX = m_stride (m*8)
    movq    %r13, %rbp
    shlq    $3, %rbp            # RBP = n_stride (n*8)

    # Alpha vector
    vbroadcastsd %xmm0, %ymm0   # YMM0 = alpha

    xorq    %rax, %rax          # RAX = i = 0

.L_loop_i:
    cmpq    %r12, %rax
    jge     .L_done_i

    # Address of B[i] (row i)
    imulq   %rbp, %rax, %rdx    # RDX = i * n_stride
    addq    %r15, %rdx          # RDX = &B[i][0]

    # Address of A column i (A[k][i] for k > i)
    # A[k*m + i] -> A + k*m_stride + i*8
    leaq    (%r14,%rax,8), %rcx # RCX = &A[0][i] (base of column i)

    # Number of columns n in R13. Process in chunks of 4 (YMM) -> 16 doubles per 4 YMMs?
    # Let's use 4 YMM accumulators (YMM1-YMM4) = 16 doubles.
    movq    %r13, %rsi          # RSI = n (remaining columns)
    xorq    %rdi, %rdi          # RDI = j = 0 (column offset)

.L_tile_j:
    cmpq    $16, %rsi
    jl      .L_remainder_j

    # Load 16 doubles (4 YMM) from B[i] into YMM1-YMM4
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd 32(%rdx,%rdi,8), %ymm2
    vmovupd 64(%rdx,%rdi,8), %ymm3
    vmovupd 96(%rdx,%rdi,8), %ymm4

    # Inner loop k from i+1 to m-1
    leaq    1(%rax), %r8        # R8 = k = i+1
    addq    %rbx, %rcx          # RCX = &A[i+1][i] (first element below diagonal)
    # RCX points to A[k][i] for current k. Stride is m_stride (RBX).

.L_loop_k:
    cmpq    %r12, %r8
    jge     .L_done_k

    # Load scalar A[k][i] from RCX
    vmovsd  (%rcx), %xmm5
    vbroadcastsd %xmm5, %ymm5   # YMM5 = A[k][i]

    # Load B[k] (16 doubles) from B + k*n_stride + j*8
    imulq   %rbp, %r8, %r9      # R9 = k * n_stride
    addq    %r15, %r9           # R9 = &B[k][0]
    addq    %rdi, %r9           # R9 = &B[k][j] (RDI is j*8? No, RDI is index j. Address offset is j*8)
    # RDI is column index. Byte offset is RDI*8.
    # We have RDI in register. Use scaled index.
    vmovupd (%r15,%r8,8), %ymm6 # Wait, B[k] base is B + k*n_stride. n_stride is in RBP.
    # B[k][j] = B + k*RBP + j*8.
    # R9 = k*RBP. %r15 = B.
    # Address = %r15 + %r9 + %rdi*8.
    leaq    (%r15,%r9), %r9     # R9 = &B[k][0]
    vmovupd (%r9,%rdi,8), %ymm6
    vmovupd 32(%r9,%rdi,8), %ymm7
    vmovupd 64(%r9,%rdi,8), %ymm8
    vmovupd 96(%r9,%rdi,8), %ymm9

    # FMA: YMM1-4 += YMM5 * YMM6-9
    vfmadd231pd %ymm6, %ymm5, %ymm1
    vfmadd231pd %ymm7, %ymm5, %ymm2
    vfmadd231pd %ymm8, %ymm5, %ymm3
    vfmadd231pd %ymm9, %ymm5, %ymm4

    # Next k
    addq    $1, %r8
    addq    %rbx, %rcx          # RCX += m_stride (next row in A column i)
    jmp     .L_loop_k

.L_done_k:
    # Scale by alpha and store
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
    jmp     .L_tile_j

.L_remainder_j:
    # Handle remaining columns (0-15) scalar or smaller vectors
    testq   %rsi, %rsi
    jz      .L_next_i

    # Use scalar loop for simplicity on remainder
    movq    %rsi, %rcx          # RCX = remaining count
    xorq    %r8, %r8            # R8 = k index (reuse)
    # Reload B[i][j] into scalar registers? Or keep in YMM and extract?
    # Simpler: Scalar loop for remainder.
    movq    %rdx, %r9           # R9 = &B[i][0]
    addq    %rdi, %r9           # R9 = &B[i][j_start] (byte address? RDI is index)
    # RDI is index. Address = RDX + RDI*8.
    leaq    (%rdx,%rdi,8), %r9  # R9 = &B[i][j]

    # Load remainder into XMM regs or stack.
    # Just do scalar loop over k for each j.
    movq    %rsi, %r10          # R10 = rem count
    xorq    %r11, %r11          # R11 = rem index (0..rem-1)

.L_rem_j_loop:
    # Load B[i][j] scalar
    vmovsd  (%r9,%r11,8), %xmm1
    # Accumulate over k
    leaq    1(%rax), %r8        # k = i+1
    leaq    (%rcx,%rax,8), %r12 # Wait, RCX is A_col_base? No, RCX was &A[0][i] earlier.
    # We messed up RCX. RCX was A column base. It advanced in k-loop.
    # Need to reset A column pointer for each j? No, A[k][i] is same for all j in this tile.
    # But we are in remainder handling for same i.
    # We must re-run k-loop for each remainder j? Or accumulate all j in k-loop.
    # Previous structure: Tile j (16) -> Loop k -> Store.
    # For remainder, we can just do scalar j loop inside k-loop? No, k-loop is inside j-tile.
    # Better: For remainder, do scalar j loop outermost, then k loop.
    # But we already loaded B[i] for main tiles.
    # Let's restart remainder logic: just scalar code for the whole row if n small, or handle tail.

    # Given complexity, let's write a simpler scalar fallback for the whole function?
    # No, requirement says "optimized". Vectorization is key.
    # I will write a clean version with 4 YMM accumulators and scalar tail.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# --- Final Submission Version ---
# I will write a complete, correct, optimized version now.

.text
.globl trmm
.p2align 4
trmm:
    # RDI=m, RSI=n, XMM0=alpha, RDX=A, RCX=B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # R12 = m
    movq    %rsi, %r13          # R13 = n
    movq    %rdx, %r14          # R14 = A
    movq    %rcx, %r15          # R15 = B

    # Strides
    movq    %r12, %rbx
    shlq    $3, %rbx            # RBX = m_stride (m*8)
    movq    %r13, %rbp
    shlq    $3, %rbp            # RBP = n_stride (n*8)

    # Alpha vector
    vbroadcastsd %xmm0, %ymm0   # YMM0 = [alpha, alpha, alpha, alpha]

    xorq    %rax, %rax          # RAX = i = 0

.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_i_done

    # Base address of B[i]
    imulq   %rbp, %rax, %rdx    # RDX = i * n_stride
    addq    %r15, %rdx          # RDX = &B[i][0]

    # Base address of A column i (A[k][i])
    leaq    (%r14,%rax,8), %rcx # RCX = &A[0][i]

    # Column loop (j) in tiles of 16 (4 YMM registers)
    movq    %r13, %rsi          # RSI = n_remaining
    xorq    %rdi, %rdi          # RDI = j_offset (index)

.L_j_tile_loop:
    cmpq    $16, %rsi
    jl      .L_j_scalar_tail

    # Load B[i][j..j+15] into YMM1-YMM4
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd 32(%rdx,%rdi,8), %ymm2
    vmovupd 64(%rdx,%rdi,8), %ymm3
    vmovupd 96(%rdx,%rdi,8), %ymm4

    # Inner loop k = i+1 .. m-1
    leaq    1(%rax), %r8        # R8 = k
    leaq    (%rcx,%rbx), %rcx   # RCX = &A[i+1][i] (advance to first subdiagonal)
    # Note: RCX now points to A[k][i] for current k. Stride RBX.

.L_k_loop:
    cmpq    %r12, %r8
    jge     .L_k_done

    # Broadcast A[k][i]
    vmovsd  (%rcx), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Load B[k][j..j+15]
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
    addq    %rbx, %rcx          # RCX += m_stride
    jmp     .L_k_loop

.L_k_done:
    # Scale by alpha and store
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1, (%rdx,%rdi,8)
    vmovupd %ymm2, 32(%rdx,%rdi,8)
    vmovupd %ymm3, 64(%rdx,%rdi,8)
    vmovupd %ymm4, 96(%rdx,%rdi,8)

    # Next tile
    addq    $16, %rdi
    subq    $16, %rsi
    jmp     .L_j_tile_loop

.L_j_scalar_tail:
    # Scalar tail for remaining columns (0-15)
    testq   %rsi, %rsi
    jz      .L_i_next

    # Use stack to save accumulators for scalar tail? Or just scalar loop.
    # Scalar loop: for each j in tail, load B[i][j], loop k, store.
    movq    %rsi, %rcx          # RCX = tail count
    xorq    %r8, %r8            # R8 = tail index (0..tail-1)

.L_tail_j_loop:
    # Load B[i][j]
    vmovsd  (%rdx,%rdi,8), %xmm1
    vmovsd  %xmm1, -8(%rsp)     # Spill to stack (8 bytes)
    # Or keep in XMM1, but k-loop needs registers.
    # Use XMM1 as accumulator.

    leaq    1(%rax), %r9        # R9 = k = i+1
    leaq    (%r14,%rax,8), %r10 # R10 = &A[0][i]
    addq    %rbx, %r10          # R10 = &A[i+1][i]

.L_tail_k_loop:
    cmpq    %r12, %r9
    jge     .L_tail_k_done

    # Load A[k][i]
    vmovsd  (%r10), %xmm2
    # Load B[k][j]
    imulq   %rbp, %r9, %r11
    addq    %r15, %r11
    vmovsd  (%r11,%rdi,8), %xmm3

    # FMA scalar: xmm1 += xmm2 * xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1

    addq    $1, %r9
    addq    %rbx, %r10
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
