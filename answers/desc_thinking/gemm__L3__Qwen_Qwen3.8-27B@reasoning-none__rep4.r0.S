# x86-64 assembly implementation of GEMM
# C = alpha * A * B + beta * C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = alpha
#   %r8  = beta
#   %r9  = C
#   %rsp + 8*0 = A (7th arg)
#   %rsp + 8*1 = B (8th arg)

    .globl gemm
    .type gemm, @function

# Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp   # 32 bytes of local space (not strictly needed but alignment)
    movq    %rsp, %r14  # save stack pointer for epilogue? Actually let's just be careful

# Let's set up:
# %rdi = ni
# %rsi = nj
# %rdx = nk
# %rcx = alpha (double)
# %r8  = beta (double)
# %r9  = C
# (%rsp) = A (after pushes, the 7th arg is at %rsp + 8*... wait)

# After 8 pushes (rbp, rbx, r12, r13, r14, r15, r10, r11) and subq $32:
# The original %rsp had the 7th arg (A) at offset 0 from old %rsp
# After 8 pushes, old %rsp is at %rsp + 8*8 = %rsp + 64
# Then we subq $32, so old %rsp is at %rsp + 64 + 32 = %rsp + 96
# A is at %rsp + 96 + 0 = %rsp + 96
# B is at %rsp + 96 + 8 = %rsp + 104

# Let's reload A and B
    movq    96(%rsp), %r12   # A
    movq    104(%rsp), %r13  # B

# Now:
# %rdi = ni
# %rsi = nj
# %rdx = nk
# %rcx = alpha
# %r8  = beta
# %r9  = C
# %r12 = A
# %r13 = B

# Convert alpha and beta from x87 to SSE? 
# Wait, System V passes doubles in xmm registers, not general purpose!
# Let me re-check the System V AMD64 ABI for x86-64 Linux:
# For doubles (8-byte), they are passed in SSE registers %xmm0, %xmm1, etc.
# The argument order is:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#   %r9  = B

# I made a mistake! Let me redo this properly.

# Actually, let me reconsider. The function signature is:
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)

# Under System V AMD64 ABI:
# Integer/pointer arguments: %rdi, %rsi, %rdx, %rcx, %r8, %r9
# Float/double arguments: %xmm0, %xmm1, %xmm2, ...
# The calling convention interleaves them in declaration order.

# So:
#   %rdi  = ni
#   %rsi  = nj
#   %rdx  = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx  = C
#   %r8   = A
#   %r9   = B

# Let me rewrite with this correct understanding.

# Start over:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    addq    $32, %rsp

# Proper setup:
    movq    %rdi, %r12   # ni
    movq    %rsi, %r13   # nj
    movq    %rdx, %r14   # nk
    movsd   %xmm0, (%rsp)   # alpha - but wait, we need to save it. Let me use a local slot.
    movsd   %xmm1, 8(%rsp)  # beta

# Actually, let me restructure. Let me use proper local variables.

# Let me rewrite the entire function from scratch.

    # I'll use a cleaner approach
    # Save callee-saved: rbx, r12-r15
    # Use r10, r11, rbp as scratch (caller-saved but we'll save rbp)
    # Actually r10, r11 are caller-saved, so we don't need to save them
    # But we do need to save rbp, rbx, r12-r15

    # Let me restart with a clean structure.

    # Actually I already have the pushes done. Let me just write the correct code.

    # Current state after my messed-up start:
    # I pushed rbp, rbx, r12, r13, r14, r15, r10, r11 and subq $32
    # Then I popped them all back and addq $32
    # So we're back to original %rsp
    # And %rdi, %rsi, %rdx, %xmm0, %xmm1, %rcx, %r8, %r9 are intact

    # Now let's do it properly:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp   # space for alpha and beta

    movq    %rdi, %r12   # ni
    movq    %rsi, %r13   # nj
    movq    %rdx, %r14   # nk
    movsd   %xmm0, (%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)   # beta
    movq    %rcx, %r15       # C
    movq    %r8, %r10        # A  (r10 is caller-saved, ok)
    movq    %r9, %r11        # B  (r11 is caller-saved, ok)

    # Now:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # (%rsp) = alpha
    # 8(%rsp) = beta
    # %r15 = C
    # %r10 = A
    # %r11 = B

    # Compute strides:
    # A has nk columns, so row stride = nk * 8 bytes
    # B has nj columns, so row stride = nj * 8 bytes
    # C has nj columns, so row stride = nj * 8 bytes

    movq    %r14, %rax
    shlq    $3, %rax       # nk * 8 = A row stride in bytes
    movq    %rax, %rbx     # save A stride

    movq    %r13, %rax
    shlq    $3, %rax       # nj * 8 = B row stride in bytes and C row stride in bytes
    movq    %rax, %rax     # C stride also nj*8

    # We'll use %r14 for nk (count) in loops
    # %r12 for ni (outer loop)
    # %r13 for nj (inner loop over columns of C)

    # Main algorithm:
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     sum = 0
    #     for k = 0 to nk-1:
    #       sum += A[i][k] * B[k][j]
    #     C[i][j] = alpha * sum + beta * C[i][j]

    # Optimized with SIMD: process multiple j's at once using SSE/AVX
    # Since nj is runtime, we'll use a hybrid: vectorize over j when possible, scalar remainder

    # Let's do a simple but reasonably optimized version:
    # Use SSE2 to process 2 doubles at a time for the k-loop accumulation
    # And vectorize over j in steps of 2 (or use AVX for 4 doubles)

    # For simplicity and correctness, let me do a scalar triple loop first,
    # then optimize. But let me do a moderate optimization with SSE2.

    # Actually, let me do a clean implementation with SSE2 vectorization over j (2 elements at a time).

    # Strategy:
    # For each i, j pair, we compute C[i][j] = alpha * dot(A[i,:], B[:,j]) + beta * C[i][j]
    # We can vectorize over j: process j and j+1 together using SSE2 (2 doubles)

    # But the k-loop needs to accumulate. Let me think...
    # For fixed i, we can load A[i][k] (scalar) and multiply by B[k][j] and B[k][j+1]
    # This is a dot product for each j, which is hard to vectorize over j efficiently
    # because A[i][k] is the same for all j in a row of A.

    # Better approach: for fixed i, accumulate over k:
    #   For each k, we add A[i][k] * B[k][0:nj] to a running sum vector over j
    # This is a "outer product" style but sequential in k.

    # Let me do: for each i:
    #   Initialize accum[0:nj] = 0
    #   For k = 0 to nk-1:
    #     a = A[i][k]
    #     For j = 0 to nj-1:
    #       accum[j] += a * B[k][j]
    #   For j = 0 to nj-1:
    #     C[i][j] = alpha * accum[j] + beta * C[i][j]

    # Vectorize the j-loop with SSE2 (2 doubles) and AVX (4 doubles) if available.
    # Let me use SSE2 for portability (2 doubles per vector).

    # Since sizes are small potentially, a clean scalar version might be fine,
    # but let me add some SSE2 optimization.

    # I'll do a scalar triple loop for clarity, with SSE2 for the inner accumulation.

    # Actually, let me just do a clean scalar implementation first to ensure correctness,
    # then add SSE2 vectorization over j.

    # Scalar version:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %r10 = A, %r11 = B, %r15 = C
    # (%rsp) = alpha, 8(%rsp) = beta

    # Loop variables:
    # %rbx = i (0 to ni-1)
    # %rax = j (0 to nj-1)  
    # %r8  = k (0 to nk-1)
    # %xmm0 = sum (reused, but we need alpha and beta too, so let's save them)

    # Let me save alpha and beta in xmm registers:
    movsd   (%rsp), %xmm1     # alpha in xmm1
    movsd   8(%rsp), %xmm2    # beta in xmm2

    # Main loop: i from 0 to ni-1
    xorl    %ebx, %ebx        # i = 0
    .Lgemm_loop_i:
    cmpq    %r12, %rbx
    jge     .Lgemm_done_i

    # For this i, process all j
    xorl    %eax, %eax        # j = 0
    .Lgemm_loop_j:
    cmpq    %r13, %rax
    jge     .Lgemm_next_i

    # Compute sum = dot(A[i,:], B[:,j])
    xorl    %r8d, %r8d        # k = 0
    pxor    %xmm0, %xmm0      # sum = 0.0

    # Load A[i][k] and B[k][j]
    # A[i][k] = A + i*nk + k
    # B[k][j] = B + k*nj + j

    .Lgemm_loop_k:
    cmpq    %r14, %r8
    jge     .Lgemm_end_k

    # Compute A[i][k]
    movq    %r12, %rax        # i
    mulq    %r14, %rax        # i * nk  -- WAIT, %r12 is ni, not i!
    # I'm confusing myself. Let me use different register names.

    # Let me redo with clearer register allocation:
    # %r12 = ni (total rows of A)
    # %r13 = nj (total cols of B, rows of C)
    # %r14 = nk (total cols of A, rows of B)
    # %r10 = A pointer
    # %r11 = B pointer
    # %r15 = C pointer
    # %xmm1 = alpha
    # %xmm2 = beta
    # %rbx = i (current row of A and C)
    # %rax = j (current col of B and C)
    # %r8  = k (current col of A and row of B)

    # But I already set %rbx = i in the loop. Let me restart the inner part.

    # This is getting messy. Let me write a clean version.

    # Let me abort this attempt and write a fresh, clean implementation.
    jmp .Lgemm_clean_start

.Lgemm_done_i:
    # We'll jump to clean start
    jmp .Lgemm_clean_start

.Lgemm_next_i:
    jmp .Lgemm_clean_start

.Lgemm_end_k:
    jmp .Lgemm_clean_start

.Lgemm_clean_start:
    # Start fresh with clean register allocation
    # Current: %r12=ni, %r13=nj, %r14=nk, %r10=A, %r11=B, %r15=C
    # (%rsp)=alpha, 8(%rsp)=beta
    # %xmm1=alpha, %xmm2=beta

    # Outer loop: i = 0 to ni-1
    xorl    %ebx, %ebx
    .Louter_i:
    cmpq    %r12, %rbx
    jge     .Lgemm_end

    # Middle loop: j = 0 to nj-1
    xorl    %eax, %eax
    .Lmid_j:
    cmpq    %r13, %rax
    jge     .Lnext_i

    # Inner loop: accumulate dot product over k
    xorl    %r8d, %r8d
    pxor    %xmm0, %xmm0
    .Linner_k:
    cmpq    %r14, %r8
    jge     .Lend_k

    # Compute A[i][k]
    movq    %rbx, %rcx        # i
    mulq    %r14, %rcx        # i * nk
    addq    %r8, %rcx         # + k
    shlq    $3, %rcx          # * 8 for double
    addq    %r10, %rcx        # A + i*nk + k

    # Compute B[k][j]
    movq    %r8, %rdx         # k
    mulq    %r13, %rdx        # k * nj
    addq    %rax, %rdx        # + j
    shlq    $3, %rdx          # * 8
    addq    %r11, %rdx        # B + k*nj + j

    # Load and multiply
    movsd   (%rcx), %xmm3     # A[i][k]
    movsd   (%rdx), %xmm4     # B[k][j]
    mulsd   %xmm4, %xmm3      # A[i][k] * B[k][j]
    addsd   %xmm3, %xmm0      # sum +=

    incq    %r8
    jmp     .Linner_k

    .Lend_k:
    # C[i][j] = alpha * sum + beta * C[i][j]
    # Compute C[i][j] address
    movq    %rbx, %rcx        # i
    mulq    %r13, %rcx        # i * nj
    addq    %rax, %rcx        # + j
    shlq    $3, %rcx          # * 8
    addq    %r15, %rcx        # C + i*nj + j

    movsd   (%rcx), %xmm3     # C[i][j]
    mulsd   %xmm2, %xmm3      # beta * C[i][j]
    mulsd   %xmm1, %xmm0      # alpha * sum
    addsd   %xmm3, %xmm0      # alpha*sum + beta*C[i][j]
    movsd   %xmm0, (%rcx)     # store back

    incq    %rax
    jmp     .Lmid_j

    .Lnext_i:
    incq    %rbx
    jmp     .Louter_i

    .Lgemm_end:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
