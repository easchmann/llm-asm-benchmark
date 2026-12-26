# SYRK operation: C = alpha * A * A^T + beta * C (lower triangle only)
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Row-major: C[n][n], A[n][m]
# Only updates C[i][j] for j <= i

.text
.global syrk
.type syrk, @function
.align 16

syrk:
    # Register assignment (System V AMD64 ABI):
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta
    # RDX = C, RCX = A
    # R8-R15, RAX, RBX, RBP, R12-R15 are callee-saved
    # XMM6-XMM15 are callee-saved

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r13        # n
    movq    %rsi, %r14        # m
    movq    %rdx, %r15        # C
    movq    %rcx, %r12        # A
    vmovsd  %xmm0, %xmm13     # alpha
    vmovsd  %xmm1, %xmm14     # beta

    # Broadcast alpha and beta to 256-bit vectors (4 doubles)
    vbroadcastsd %xmm13, %ymm13   # alpha_vec
    vbroadcastsd %xmm14, %ymm14   # beta_vec

    # Scale factor for byte addressing: 8 bytes per double
    movq    $8, %rax

    # Outer loop over i (rows of C and A)
    xorq    %rbx, %rbx        # i = 0
.L_outer_i:
    cmpq    %r13, %rbx
    jge     .L_done

    # Precompute row pointers for this i
    # C_i = C + i * n * 8
    # A_i = A + i * m * 8
    movq    %rbx, %rbp
    imulq   %r13, %rbp        # i * n
    shlq    $3, %rbp          # * 8
    leaq    (%r15,%rbp), %rbp # C_i

    movq    %rbx, %r8
    imulq   %r14, %r8         # i * m
    shlq    $3, %r8           # * 8
    leaq    (%r12,%r8), %r8   # A_i

    # Inner loop over j from 0 to i (lower triangle)
    xorq    %r9, %r9          # j = 0
.L_inner_j:
    cmpq    %rbx, %r9
    jg      .L_next_i

    # Process j in chunks of 4 (AVX2, 256-bit = 4 doubles)
    # We'll handle remainder with scalar code
    movq    %r9, %r10
    andq    $-4, %r10         # j_aligned = j & ~3
    # But since j starts at 0 and increments by 4, we can just use j directly
    # Actually, let's restructure: vector loop for j=0 to i step 4, then scalar tail

    # Vector loop
    xorq    %r10, %r10        # k = 0 (column index in A)
.L_vec_k:
    cmpq    %r14, %r10
    jge     .L_vec_k_done

    # Load A[i][k:k+3]
    vmovupd (%r8,%r10,8), %ymm0

    # Load C[j][k:k+3] for j, j+1, j+2, j+3
    # But we're computing for fixed i, varying j.
    # Actually, SYRK: C[i][j] = sum_k A[i][k] * A[j][k]
    # For fixed i, we iterate j <= i.
    # For each j, we need dot product of row i and row j of A.
    # So inner loop over k.
    # This is inefficient for vectorization because each j needs separate accumulation.
    # Better: swap loops? But j only goes to i, not n.
    # Alternative: for each k, update all j <= i.
    # This is the standard SYRK optimization: loop over k outer, then i, then j.
    # But here we have i outer, j inner, k innermost.
    # Let's restructure the loops for better vectorization.

    # We need to restart with better loop structure.

    jmp     .L_restructure

# Let me rewrite with k as outermost loop for vectorization
# Standard SYRK: for k=0..m-1, for i=0..n-1, for j=0..i: C[i][j] += alpha * A[i][k] * A[j][k]
# Then scale C by beta and add.
# Actually: C = alpha*A*A^T + beta*C
# So we can scale C by beta first, then do rank-m update.

.L_restructure:
    # First, scale lower triangle of C by beta
    # Then for each k, do rank-1 update: C += alpha * A_col_k * A_col_k^T (lower triangle)

    # Scale C by beta (lower triangle only)
    xorq    %rbx, %rbx        # i = 0
.L_scale_i:
    cmpq    %r13, %rbx
    jge     .L_scale_done

    # C_i = C + i*n*8
    movq    %rbx, %rbp
    imulq   %r13, %rbp
    shlq    $3, %rbp
    leaq    (%r15,%rbp), %rbp

    xorq    %r9, %r9          # j = 0
.L_scale_j:
    cmpq    %rbx, %r9
    jg      .L_scale_next_i

    vmovsd  (%rbp,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r9,8)

    incq    %r9
    jmp     .L_scale_j

.L_scale_next_i:
    incq    %rbx
    jmp     .L_scale_i

.L_scale_done:
    # Now rank-m update: for each k, add alpha * A[:,k] * A[:,k]^T to lower triangle
    xorq    %r10, %r10        # k = 0
.L_k_outer:
    cmpq    %r14, %r10
    jge     .L_all_done

    # Load column k of A into vector registers? Better: iterate i, load A[i][k], then update row i
    # For each i, we have scalar a_ik = A[i][k]
    # Then for j=0..i: C[i][j] += alpha * a_ik * A[j][k]
    # We can vectorize the j loop.

    xorq    %rbx, %rbx        # i = 0
.L_i_middle:
    cmpq    %r13, %rbx
    jge     .L_k_next

    # Compute A_i = A + i*m*8
    movq    %rbx, %r8
    imulq   %r14, %r8
    shlq    $3, %r8
    leaq    (%r12,%r8), %r8

    # Load a_ik = A[i][k]
    vmovsd  (%r8,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # broadcast to 4 lanes
    vmulpd  %ymm13, %ymm0, %ymm0    # alpha * a_ik

    # C_i = C + i*n*8
    movq    %rbx, %rbp
    imulq   %r13, %rbp
    shlq    $3, %rbp
    leaq    (%r15,%rbp), %rbp

    # Now update C[i][j] for j=0..i
    # Vectorized j loop
    xorq    %r9, %r9          # j = 0
.L_j_vec:
    leaq    4(%r9), %r11
    cmpq    %rbx, %r11
    jg      .L_j_scalar

    # Load A[j:j+3][k]
    vmovupd (%r12,%r9,8), %ymm1       # Wait, A is row-major: A[j][k] at A + j*m*8 + k*8
    # Need to compute A_j = A + j*m*8 for each j? That's expensive.
    # Better: precompute A_col_k pointer? But A is row-major, so column k is strided.
    # We can load A[j][k] for j, j+1, j+2, j+3 using gather? No AVX2 gather for double.
    # Alternative: transpose A? Not allowed.
    # So we have to load scalar A[j][k] and broadcast.
    # This kills vectorization.
    # Let's think differently.

    # The original loop order i, j, k with k innermost is actually good for vectorizing k.
    # For fixed i, j: C[i][j] = sum_k A[i][k] * A[j][k]
    # We can vectorize the k loop.
    # For each i, j pair, we compute dot product of row i and row j.
    # Since j <= i, we can load chunks of row i and row j.

    # Let's go back to original structure but vectorize k loop.
    # We'll use the first version but with vectorized k.

    jmp     .L_original_vectorized

.L_original_vectorized:
    # We already scaled C by beta above.
    # Now do i, j loops with vectorized k.

    # But we need to redo from start. Let's just write the whole thing cleanly.

    # Pop saved registers and return for now? No, must implement.

    # Let me write a clean implementation from scratch in the next block.

    # Actually, I'll continue from .L_scale_done but with proper vectorization.
    # The problem is loading A[j][k] for vectorized j.
    # Solution: vectorize over k instead.

    # For each i from 0 to n-1:
    #   For each j from 0 to i:
    #       Compute dot product of A[i][:] and A[j][:] using vectorized k loop
    #       C[i][j] = beta*C[i][j] + alpha*dot

    # This is good because k loop is long (m) and contiguous.
    # We can load 4 elements from row i and row j at a time.

    # Let's implement this.

    xorq    %rbx, %rbx        # i = 0
.L_i_outer:
    cmpq    %r13, %rbx
    jge     .L_all_done

    # A_i = A + i*m*8
    movq    %rbx, %r8
    imulq   %r14, %r8
    shlq    $3, %r8
    leaq    (%r12,%r8), %r8

    # C_i = C + i*n*8
    movq    %rbx, %rbp
    imulq   %r13, %rbp
    shlq    $3, %rbp
    leaq    (%r15,%rbp), %rbp

    xorq    %r9, %r9          # j = 0
.L_j_outer:
    cmpq    %rbx, %r9
    jg      .L_i_next

    # A_j = A + j*m*8
    movq    %r9, %r10
    imulq   %r14, %r10
    shlq    $3, %r10
    leaq    (%r12,%r10), %r10

    # C_ij = C + i*n*8 + j*8 = C_i + j*8
    leaq    (%rbp,%r9,8), %r11

    # Compute dot product: sum_k A[i][k] * A[j][k]
    vxorpd  %ymm15, %ymm15, %ymm15   # accumulator = 0
    xorq    %r10, %r10        # k = 0

.L_k_vec:
    leaq    4(%r10), %rax
    cmpq    %r14, %rax
    jg      .L_k_scalar

    # Load 4 elements from row i and row j
    vmovupd (%r8,%r10,8), %ymm0     # A[i][k:k+3]
    vmovupd (%r10,%r10,8), %ymm1    # A[j][k:k+3] -- WAIT! %r10 is A_j, but index is %r10? Conflict!
    # %r10 holds A_j pointer, but we're using %r10 as loop index k.
    # Need separate register for k.

    # Let's use %rax for k.
    movq    %r10, %rax        # k
    # But %r10 is A_j. Let's rename.

    jmp     .L_fix_registers

.L_fix_registers:
    # Registers:
    # %rbx = i
    # %r9  = j
    # %r8  = A_i
    # %r10 = A_j
    # %r11 = C_ij
    # Need k loop index. Use %rax (caller-saved, ok)
    # %r12 = A base (saved)
    # %r13 = n
    # %r14 = m
    # %r15 = C base
    # %ymm13 = alpha
    # %ymm14 = beta
    # %ymm15 = accumulator

    xorq    %rax, %rax        # k = 0
.L_k_vec_loop:
    leaq    4(%rax), %rdx
    cmpq    %r14, %rdx
    jg      .L_k_scalar_loop

    vmovupd (%r8,%rax,8), %ymm0     # A_i[k:k+3]
    vmovupd (%r10,%rax,8), %ymm1    # A_j[k:k+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm15, %ymm15
    addq    $4, %rax
    jmp     .L_k_vec_loop

.L_k_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_k_done

    vmovsd  (%r8,%rax,8), %xmm0
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm15, %xmm15   # add to low lane
    incq    %rax
    jmp     .L_k_scalar_loop

.L_k_done:
    # Horizontal sum of %ymm15
    vextractf128 $1, %ymm15, %xmm0
    vaddpd  %xmm0, %xmm15, %xmm15
    vhaddpd %xmm15, %xmm15, %xmm15
    vhaddpd %xmm15, %xmm15, %xmm15
    # Result in low 64 bits of %xmm15

    # Load C[i][j], compute beta*C + alpha*dot
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0    # beta * C
    vmulsd  %xmm13, %xmm15, %xmm15  # alpha * dot
    vaddsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    # Next j
    incq    %r9
    jmp     .L_j_outer

.L_i_next:
    incq    %rbx
    jmp     .L_i_outer

.L_all_done:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# The above has a bug: in .L_k_vec_loop, %r10 is A_j, but we use (%r10,%rax,8) which is correct.
# But earlier we had conflict with %r10 as k. Fixed by using %rax for k.
# Also, in .L_k_scalar_loop, we use %xmm15 low lane for accumulation, but %ymm15 has vector sum.
# We need to add scalar to the vector accumulator properly.
# Better: keep scalar accumulation in separate register, then add to vector at end.
# Or just use scalar for the whole tail.

# Let's fix the scalar tail: accumulate in %xmm12, then add to %ymm15 low lane.
# Actually, simpler: do horizontal sum of vector part, then add scalar products.

# Revised k loop:
# Vector loop accumulates in %ymm15.
# Scalar loop accumulates in %xmm12.
# After loops: hsum %ymm15 -> %xmm15, then add %xmm12.

# Also, we need to ensure %xmm15 is zeroed properly.

# Let me rewrite the kernel cleanly.

# But the code is getting long. I'll provide a complete, corrected version.

# Actually, the above structure is mostly correct. Let me fix the issues:
# 1. In .L_k_scalar_loop, we use vaddsd to %xmm15, but %xmm15 is the low 128 of %ymm15 which has vector data.
#    This corrupts the vector sum. We should accumulate scalar part separately.
# 2. Horizontal sum at end: vextractf128 $1, %ymm15, %xmm0; vaddpd %xmm0, %xmm15, %xmm15; then vhaddpd twice.
#    But %xmm15 now has sum of 4 elements in low 64? Actually vhaddpd adds pairs.
#    For 4 elements: vhaddpd -> [a0+a1, a2+a3, ...]; vhaddpd -> [a0+a1+a2+a3, ...].
#    So yes, low 64 bits have total sum.
# 3. Then add scalar accumulation.

# Let's write the final corrected version.
