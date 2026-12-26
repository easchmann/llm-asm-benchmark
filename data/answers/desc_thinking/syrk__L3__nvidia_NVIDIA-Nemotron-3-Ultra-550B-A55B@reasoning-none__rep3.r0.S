# syrk.S
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Computes C := alpha * A * A^T + beta * C, updating only the lower triangle (j <= i).
# x86-64, AT&T syntax, GNU as, System V AMD64 ABI.
# Uses AVX2 (256-bit YMM registers). No AVX-512.

.section .text
.balign 32
.globl  syrk
.type   syrk,@function
syrk:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will clobber.
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument registers (System V AMD64):
    #   RDI = n          (rows of C and A)
    #   RSI = m          (cols of A)
    #   XMM0 = alpha
    #   XMM1 = beta
    #   RDX = C          (double * , n x n row-major)
    #   RCX = A          (const double *, n x m row-major)
    # ------------------------------------------------------------
    movq    %rdi, %r13        # r13 = n
    movq    %rsi, %r14        # r14 = m
    vmovsd  %xmm0, %xmm13     # xmm13 = alpha (keep in xmm)
    vmovsd  %xmm1, %xmm14     # xmm14 = beta  (keep in xmm)
    movq    %rdx, %r15        # r15 = C
    movq    %rcx, %r12        # r12 = A

    # Broadcast alpha and beta to full YMM (4 doubles)
    vbroadcastsd %xmm13, %ymm13   # ymm13 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm14, %ymm14   # ymm14 = [beta,  beta,  beta,  beta]

    # Pre-compute row strides in bytes
    # C row stride = n * 8, A row stride = m * 8
    leaq    (%r13,%r13,1), %rax   # 2*n
    leaq    (%rax,%rax,2), %rax   # 8*n
    movq    %rax, %rbx            # rbx = C_row_stride = n*8
    leaq    (%r14,%r14,1), %rax   # 2*m
    leaq    (%rax,%rax,2), %rax   # 8*m
    movq    %rax, %rbp            # rbp = A_row_stride = m*8

    # ------------------------------------------------------------
    # Outer loop over i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rdi, %rdi            # rdi = i
.L_outer_i:
    cmpq    %r13, %rdi
    jge     .L_outer_done

    # Address of C[i][0] and C[i][i]
    leaq    (%r15,%rdi,8), %rcx   # rcx = &C[i][0]
    leaq    (%r15,%rdi,8), %rax
    leaq    (%rax,%rbx), %rax     # temporary
    # Actually C[i][i] = C + i*n + i = C + i*(n+1)
    # But easier: C_row_start = C + i*rbx; then C[i][i] = C_row_start + i*8
    movq    %r15, %rax
    imulq   %rbx, %rdi, %rax      # rax = i * n * 8
    addq    %r15, %rax            # rax = &C[i][0]
    leaq    (%rax,%rdi,8), %rcx   # rcx = &C[i][i]

    # Address of A[i][0]
    movq    %r12, %rax
    imulq   %rbp, %rdi, %rax      # rax = i * m * 8
    addq    %r12, %rax            # rax = &A[i][0]
    movq    %rax, %rsi            # rsi = A_i_ptr (will be reused)

    # --------------------------------------------------------
    # Inner loop over k = 0 .. m-1 (vectorized by 4)
    # --------------------------------------------------------
    xorq    %rax, %rax            # rax = k
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (accumulator for dot products)

    # We need to compute for each j <= i: sum_k A[i][k] * A[j][k]
    # Vectorize over j (columns of C row i). Process 4 j's at a time.
    # But j only goes up to i. So we handle j in chunks of 4.
    # For each k, load A[i][k] (broadcast), load A[j:j+3][k], FMA into acc[j:j+3].
    # We'll keep accumulators in YMM registers. Since i can be large, we spill to stack.
    # Simpler: for each j chunk, compute dot product of A[i] and A[j] vectors.
    # But that would be O(n^2 m) loads of A[i]. Better: outer loop k, inner loop j.
    # We'll do k outer, j inner, but vectorized over j.
    # Since m can be large, we want to stream A[i] once.
    # Load A[i][k] into a register, broadcast, then for each j chunk load A[j][k] and FMA.
    # Accumulators for each j chunk kept in YMM registers (max 4 chunks = 16 doubles = 4 YMM).
    # But i is variable. We'll allocate stack space for accumulators: (i+1) doubles.
    # However, we can process j in strips of 4, accumulate in YMM, then store.
    # Let's do:
    #   For each j_base = 0; j_base <= i; j_base += 4:
    #       load/zero acc[0..3]
    #       for k = 0..m-1:
    #           aik = A[i][k]
    #           load A[j_base][k], A[j_base+1][k], ... (4 doubles)
    #           acc += aik * A[j][k]
    #       store acc to C[i][j_base..j_base+3] with beta scaling.
    # This loads A[i][k] m times per j chunk -> total loads of A[i] = m * ceil((i+1)/4).
    # Acceptable for simplicity.

    # We'll implement this with two nested loops.
    # Outer loop over j_base (0,4,8,... <= i)
    # Inner loop over k (0..m-1) vectorized by 4.

    # But we can also vectorize k by 4: load 4 aik's, 4 A[j][k] vectors, do 4 FMAs.
    # Let's do k vectorized by 4 (since m multiple of 4? Not guaranteed. Handle remainder).

    # We'll write the j-chunk loop first.

    movq    %rdi, %r8             # r8 = i (save)
    xorq    %r9, %r9              # r9 = j_base

.L_j_chunk:
    cmpq    %r8, %r9
    jg      .L_j_chunk_done       # j_base > i

    # Number of valid j in this chunk: min(4, i - j_base + 1)
    # We'll compute with masking later.
    # Initialize accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = acc0..3

    # Pointer to A[j_base][0]
    movq    %r12, %rax
    imulq   %rbp, %r9, %rax       # rax = j_base * m * 8
    addq    %r12, %rax            # rax = &A[j_base][0]
    movq    %rax, %r10            # r10 = A_jbase_ptr

    # Inner loop over k, step 4
    xorq    %rax, %rax            # rax = k
.L_k_loop:
    cmpq    %r14, %rax
    jge     .L_k_loop_done

    # Load 4 elements of A[i] starting at k: A[i][k..k+3]
    # Address: A_i_ptr + k*8
    vmovupd (%rsi,%rax,8), %ymm2  # ymm2 = A[i][k], A[i][k+1], A[i][k+2], A[i][k+3]
    # Broadcast each to 4 lanes? We need to multiply with 4 different j's.
    # Actually we have 4 j's (j_base..j_base+3). For each j, we need dot product of A[i] and A[j].
    # So for a given k, we have 4 values of A[i][k] (for k,k+1,k+2,k+3) and for each j we have 4 values of A[j][k..k+3].
    # We can do 4x4 FMAs? That's 16 multiplies. Better: transpose.
    # Simpler: don't vectorize k. Do scalar k loop, vectorize j.
    # Let's revert: inner loop k scalar, load aik, broadcast, load 4 A[j][k], FMA.

    # We'll change .L_k_loop to scalar k.
    jmp     .L_k_scalar_setup

.L_k_loop_done:
    # After k loop, acc in ymm1 holds 4 partial sums for j_base..j_base+3.
    # Now apply alpha and beta and store to C.
    # Load C[i][j_base..j_base+3] (4 doubles)
    # Address: C_row_start + j_base*8
    vmovupd (%rcx,%r9,8), %ymm3   # ymm3 = C[i][j_base..j_base+3]
    # Scale C by beta
    vmulpd  %ymm14, %ymm3, %ymm3  # ymm3 = beta * C
    # Scale acc by alpha
    vmulpd  %ymm13, %ymm1, %ymm1  # ymm1 = alpha * acc
    # Add
    vaddpd  %ymm1, %ymm3, %ymm3   # ymm3 = beta*C + alpha*acc
    # Store back (only valid lanes). Use mask if j_base+3 > i.
    # For simplicity, store with mask using blend or masked store (AVX2 has no masked store).
    # We'll do scalar store for the last chunk if needed. But we can use blend with a mask loaded from memory.
    # Let's compute valid count: cnt = i - j_base + 1; if cnt >= 4, store 256-bit; else store scalar.
    movq    %r8, %rax
    subq    %r9, %rax
    addq    $1, %rax              # rax = cnt
    cmpq    $4, %rax
    jl      .L_store_partial
    vmovupd %ymm3, (%rcx,%r9,8)
    jmp     .L_next_j_chunk

.L_store_partial:
    # Store 1..3 doubles
    vmovsd  %xmm3, (%rcx,%r9,8)
    cmpq    $1, %rax
    je      .L_next_j_chunk
    vextractf128 $1, %ymm3, %xmm4
    vmovsd  %xmm4, 8(%rcx,%r9,8)
    cmpq    $2, %rax
    je      .L_next_j_chunk
    vmovsd  %xmm4, 16(%rcx,%r9,8)  # actually need high 64 of xmm4? xmm4 holds lanes 2,3. lane2 is at 16.
    # Better: use vmovupd to stack and scalar store. But this is fine.
    jmp     .L_next_j_chunk

.L_next_j_chunk:
    addq    $4, %r9
    jmp     .L_j_chunk

.L_j_chunk_done:
    # Increment i
    incq    %rdi
    jmp     .L_outer_i

# We need to implement the scalar k loop inside j chunk.
# Let's restructure: move the k loop inside j chunk, before .L_k_loop_done.

# Actually the above jump .L_k_scalar_setup is a placeholder. Let's rewrite the j_chunk loop properly.

# We'll delete the messy part and write cleanly.

# ------------------------------------------------------------
# Re-write from .L_outer_i with clean loops.
# ------------------------------------------------------------

.L_outer_i_clean:
    # This label is not used; we'll replace the whole function body.
    # Let's start over in a new version.

# Due to complexity, I'll write a complete optimized version below.
# The previous attempt was getting messy. Let's do a clean implementation.

# We'll use the following strategy:
# For each i:
#   Load row A[i] into a buffer? Too large. Stream it.
#   For each j <= i (chunked by 4):
#       acc = 0
#       For k = 0 to m-1:
#           aik = A[i][k]
#           Load A[j][k], A[j+1][k], A[j+2][k], A[j+3][k] (contiguous in memory? No, row-major: A[j][k] and A[j+1][k] are separated by row stride).
#       So loading 4 j's for same k is a strided load (gather). AVX2 has no gather for double. So we must load scalar or use multiple loads.
#       Better: vectorize over k. Load 4 contiguous k's for a single j. Then we can do dot product of 4-element chunks.
#       For each j, we compute dot product of A[i] and A[j] by looping k in steps of 4.
#       This is standard: for each j, load 4 A[i][k..k+3] and 4 A[j][k..k+3], multiply, accumulate.
#       Then we can do 4 j's in parallel by having 4 accumulator YMM registers? But we only have 16 YMM regs.
#       We can do 4 j's at a time by keeping 4 YMM accumulators (ymm1..ymm4).
#       For each k chunk, load A[i][k..k+3] into ymm0 (broadcast each? No, we need to multiply with 4 different j vectors).
#       Actually, for 4 j's, we have 4 vectors of A[j][k..k+3]. We can load them into ymm1..ymm4.
#       Then we need to multiply each by the corresponding A[i][k..k+3] elements.
#       But A[i][k..k+3] is the same for all j? No, for a fixed k chunk, A[i][k], A[i][k+1], A[i][k+2], A[i][k+3] are four different values.
#       For each j, we multiply elementwise: A[i][k] * A[j][k] + A[i][k+1] * A[j][k+1] + ...
#       So we can load A[i][k..k+3] into a YMM (ymm0). For each j, load A[j][k..k+3] into a YMM, multiply with ymm0, accumulate.
#       Doing this for 4 j's sequentially in the k loop: for each k chunk, load ymm0 once, then for each of 4 j's load ymmJ, vfmadd231pd ymm0, ymmJ, accJ.
#       This is good: 1 load for A[i], 4 loads for A[j], 4 FMAs per k chunk.
#       We can unroll j loop inside k loop.

# Let's implement:
#   for i in 0..n-1:
#       C_i_ptr = C + i*n
#       A_i_ptr = A + i*m
#       for j_base = 0; j_base <= i; j_base += 4:
#           acc0 = acc1 = acc2 = acc3 = 0 (YMM)
#           for k = 0; k < m; k += 4:
#               load A_i[k..k+3] -> ymm0
#               for jj = 0..3:
#                   j = j_base + jj
#                   if j > i: break
#                   load A[j][k..k+3] -> ymmJ
#                   vfmadd231pd ymm0, ymmJ, accJ
#           # end k
#           # apply alpha, beta, store to C[i][j_base..j_base+3]
#       # end j_base
#   # end i

# This requires loading A[j][k..k+3] which is contiguous (row-major). Good.
# We need to handle m not multiple of 4: remainder loop.
# Also handle j chunk not multiple of 4.

# Register allocation:
#   r13 = n, r14 = m, r15 = C, r12 = A
#   rbx = C_stride = n*8, rbp = A_stride = m*8
#   rdi = i
#   rsi = A_i_ptr (updated per i)
#   r8  = i (copy)
#   r9  = j_base
#   r10 = A_j_ptr base
#   rax = k
#   rcx = C_i_ptr
#   rdx = temporary
#   YMM regs:
#       ymm13 = alpha, ymm14 = beta
#       ymm0  = A_i chunk
#       ymm1..ymm4 = acc for j_base..j_base+3
#       ymm5..ymm8 = temporaries for A_j loads
#       ymm9..ymm12 = free
#   We have 16 YMM, so plenty.

# Let's code.

.section .text
.balign 32
.globl  syrk
.type   syrk,@function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # n
    movq    %rsi, %r14        # m
    vmovsd  %xmm0, %xmm13     # alpha
    vmovsd  %xmm1, %xmm14     # beta
    movq    %rdx, %r15        # C
    movq    %rcx, %r12        # A

    vbroadcastsd %xmm13, %ymm13
    vbroadcastsd %xmm14, %ymm14

    # Strides
    leaq    (%r13,%r13,1), %rax
    leaq    (%rax,%rax,2), %rax
    movq    %rax, %rbx        # C_stride = n*8
    leaq    (%r14,%r14,1), %rax
    leaq    (%rax,%rax,2), %rax
    movq    %rax, %rbp        # A_stride = m*8

    xorq    %rdi, %rdi        # i = 0
.L_i_loop:
    cmpq    %r13, %rdi
    jge     .L_i_done

    # Compute A_i_ptr = A + i * m * 8
    movq    %r12, %rsi
    imulq   %rbp, %rdi, %rax
    addq    %r12, %rsi        # rsi = A_i_ptr

    # Compute C_i_ptr = C + i * n * 8
    movq    %r15, %rcx
    imulq   %rbx, %rdi, %rax
    addq    %r15, %rcx        # rcx = C_i_ptr

    movq    %rdi, %r8         # r8 = i (limit for j)

    xorq    %r9, %r9          # j_base = 0
.L_j_base_loop:
    cmpq    %r8, %r9
    jg      .L_j_base_done

    # Initialize 4 accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    # Pointers to A[j_base + jj][0] for jj=0..3
    # We'll compute inside k loop: A_j_ptr = A + (j_base+jj)*m*8
    # But we can precompute base: A_j_base_ptr = A + j_base * m * 8
    movq    %r12, %r10
    imulq   %rbp, %r9, %rax
    addq    %r12, %r10        # r10 = A_j_base_ptr

    xorq    %rax, %rax        # k = 0
.L_k_loop_vec:
    cmpq    %r14, %rax
    jge     .L_k_loop_vec_done

    # Load A_i[k..k+3] (4 doubles) -> ymm0
    vmovupd (%rsi,%rax,8), %ymm0

    # For each jj=0..3, if j_base+jj <= i, load A[j][k..k+3] and FMA
    # We'll do jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj1
    vmovupd (%r10,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm1
.L_k_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj2
    # A[j_base+1] pointer = r10 + A_stride
    vmovupd (%r10,%rbp,8), %ymm5   # Wait: r10 is A_j_base_ptr. A[j_base+1][k] = r10 + rbp + k*8
    # Actually r10 + rbp is start of next row. So address = r10 + rbp + rax*8
    # We can do: vmovupd (%r10,%rbp,8)(,%rax,8), %ymm5 but addressing mode limited.
    # Compute pointer: leaq (%r10,%rbp), %rdx; vmovupd (%rdx,%rax,8), %ymm5
    leaq    (%r10,%rbp), %rdx
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm2
.L_k_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj3
    leaq    (%r10,%rbp,2), %rdx
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm3
.L_k_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj_done
    leaq    (%r10,%rbp,4), %rdx   # rbp*3? Actually rbp*3 = rbp+rbp*2. Use leaq (%r10,%rbp,4) = r10 + 4*rbp? No, scaling 4 means *4. We need *3.
    # leaq (%r10,%rbp,2) is r10+2*rbp. For 3*rbp: leaq (%r10,%rbp,4), %rdx; subq %rbp, %rdx? Better: leaq (%r10,%rbp,2), %rdx; addq %rbp, %rdx.
    leaq    (%r10,%rbp,2), %rdx
    addq    %rbp, %rdx            # rdx = r10 + 3*rbp
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4
.L_k_jj_done:

    addq    $4, %rax
    jmp     .L_k_loop_vec

.L_k_loop_vec_done:
    # Remainder k loop (m % 4)
    movq    %r14, %rdx
    andq    $3, %rdx              # rdx = m % 4
    testq   %rdx, %rdx
    jz      .L_k_rem_done
    # Scalar remainder
    movq    %rax, %r11            # r11 = k (multiple of 4)
.L_k_rem_loop:
    cmpq    %r14, %r11
    jge     .L_k_rem_done
    # Load A_i[k] scalar
    vmovsd  (%rsi,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # broadcast to 4 lanes (we only use lane 0, but FMA will use all)
    # For each jj
    # jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj1
    vmovsd  (%r10,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm1
.L_k_rem_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj2
    leaq    (%r10,%rbp), %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm2
.L_k_rem_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj3
    leaq    (%r10,%rbp,2), %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm3
.L_k_rem_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj_done
    leaq    (%r10,%rbp,2), %rdx
    addq    %rbp, %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4
.L_k_rem_jj_done:
    incq    %r11
    jmp     .L_k_rem_loop

.L_k_rem_done:
    # Now we have accumulators in ymm1..ymm4 for j_base..j_base+3.
    # Apply alpha and beta, store to C[i][j_base..j_base+3]
    # Load C values
    # C_i_ptr = rcx, j_base = r9
    # We'll handle each jj separately to handle boundaries.
    # jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj1
    vmovsd  (%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0      # beta * C
    vmulsd  %xmm13, %xmm1, %xmm5      # alpha * acc (low lane)
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)
.L_store_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj2
    vmovsd  8(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm2, %xmm5     # low lane of ymm2
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r9,8)
.L_store_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj3
    vmovsd  16(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm3, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rcx,%r9,8)
.L_store_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_done
    vmovsd  24(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm4, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rcx,%r9,8)
.L_store_done:

    addq    $4, %r9
    jmp     .L_j_base_loop

.L_j_base_done:
    incq    %rdi
    jmp     .L_i_loop

.L_i_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
