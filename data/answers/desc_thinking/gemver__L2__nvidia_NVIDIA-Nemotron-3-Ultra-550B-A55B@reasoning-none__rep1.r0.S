.file   "gemver.S"
.text
.globl  gemver
.type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
# Registers (System V AMD64 ABI):
# RDI = n
# XMM0 = alpha
# XMM1 = beta
# RSI = A
# RDX = u1
# RCX = v1
# R8  = u2
# R9  = v2
# Stack: [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A
    movq    %rdx, %r14        # r14 = u1
    movq    %rcx, %r15        # r15 = v1
    movq    %r8,  %rbx        # rbx = u2
    movq    %r9,  %rbp        # rbp = v2

    # Save stack arguments
    movq    56(%rsp), %rsi    # rsi = w
    movq    64(%rsp), %rdx    # rdx = x
    movq    72(%rsp), %rcx    # rcx = y
    movq    80(%rsp), %r8     # r8  = z

    # Save alpha and beta to stack (callee-saved xmm not available, use memory)
    subq    $32, %rsp
    movsd   %xmm0, 16(%rsp)   # save alpha
    movsd   %xmm1, 24(%rsp)   # save beta

    # ---------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    testq   %r12, %r12
    jle     step1_done
    movq    $0, %rdi          # i = 0
step1_outer_loop:
    # Load u1[i] and u2[i]
    movsd   (%r14,%rdi,8), %xmm2      # u1[i]
    movsd   (%rbx,%rdi,8), %xmm3      # u2[i]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm3, %ymm3         # ymm3 = [u2[i], u2[i], u2[i], u2[i]]

    movq    $0, %rax          # j = 0
step1_inner_loop:
    # Load v1[j:j+3] and v2[j:j+3]
    vmovupd (%r15,%rax,8), %ymm0      # v1[4]
    vmovupd (%rbp,%rax,8), %ymm1      # v2[4]

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm2, %ymm0, %ymm0       # u1[i]*v1
    vfmadd231pd %ymm3, %ymm1, %ymm0   # + u2[i]*v2

    # Load A[i*n + j:j+3], add, store
    leaq    (%r13,%rdi,8), %r9        # base = A + i*n*8
    vaddpd  (%r9,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      step1_inner_loop

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step1_outer_loop
step1_done:

    # ---------------------------------------------------------
    # Step 2: x = x + beta * A^T * y + z
    # ---------------------------------------------------------
    # First compute t = beta * A^T * y, then x += t + z
    # We accumulate t in registers and add to x at the end.
    testq   %r12, %r12
    jle     step2_done

    # Initialize accumulators for t[0..3] to zero
    vxorpd  %ymm4, %ymm4, %ymm4       # t0-3
    vxorpd  %ymm5, %ymm5, %ymm5       # t4-7
    vxorpd  %ymm6, %ymm6, %ymm6       # t8-11
    vxorpd  %ymm7, %ymm7, %ymm7       # t12-15
    # Use ymm8-11 for more accumulators if needed, but we can loop over i
    # We'll process 4 j elements per inner loop, and 4 i per outer iteration? 
    # Simpler: loop i outer, j inner vectorized by 4.

    movq    $0, %rdi          # i = 0
step2_outer_loop:
    # Load y[i]
    movsd   (%rcx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = y[i]

    movq    $0, %rax          # j = 0
step2_inner_loop:
    # Load A[i*n + j:j+3] (row i, columns j..j+3)
    leaq    (%r13,%rdi,8), %r9        # base = A + i*n*8
    vmovupd (%r9,%rax,8), %ymm1       # A[i][j:j+3]

    # Multiply by y[i]: ymm1 *= ymm0
    vmulpd  %ymm0, %ymm1, %ymm1

    # Accumulate into t[j:j+3] (which is x's contribution)
    # We need to accumulate per j. Since j increments by 4, we can have 4 accumulator registers for 16 elements?
    # But n is arbitrary. We'll use a single accumulator array in memory? Too slow.
    # Instead, we can accumulate directly into x later. But we need beta*A^T*y + z added to x.
    # Let's compute t = beta*A^T*y in a temporary array? But we have no scratch memory.
    # We can accumulate in registers for a block of j, then write to x.
    # Since we have 16 ymm registers, we can accumulate 16*4 = 64 elements at a time.
    # We'll do loop tiling: process j in chunks of 64 (16 vectors).
    # But for simplicity and correctness with any n, we'll do scalar accumulation per j in registers? 
    # Actually, we can accumulate in 4 ymm registers for 16 consecutive j's, then write out, then next 16.
    # However, the inner loop is over j, outer over i. So for each i, we add y[i]*A[i][j] to t[j].
    # This is a rank-1 update to t. We can vectorize over j.
    # We'll use 4 accumulators (ymm4-7) for 16 elements, and loop j by 16.
    # But we need to handle arbitrary n. Let's do a simple vectorized version with 4 accumulators and handle remainder.

    # We'll restructure: outer loop j in chunks of 16, inner loop i.
    # That's better for A^T access? Actually A is row-major, A^T is column-major. 
    # Accessing A[i*n + j] with fixed j and varying i is strided (bad).
    # Better to keep outer loop i, inner loop j vectorized, and accumulate into multiple registers for different j chunks.
    # We can have 4 accumulators for j=0..15, then next 4 for j=16..31, etc. But number of accumulators limited.
    # Given register pressure, we'll do a simple version: accumulate in memory for t.
    # But we have no allocated memory. We can use the stack? We have 32 bytes allocated, not enough.
    # We can allocate t on stack: size n*8. But n is runtime, could be large. Not safe.
    # Alternative: compute x directly by reading x, adding z, and accumulating beta*A^T*y on the fly.
    # We can do: for each j, compute t_j = z_j + x_j, then for each i add beta*y_i*A_ij, then write back.
    # But that would be O(n^2) loads of x and z. Better to load x and z once.
    # Let's load x and z into registers in chunks? Not enough registers.
    # We'll do the following: 
    # 1. Copy x to a temporary array? No.
    # 2. Since we have to update x in place, we can do:
    #    x = x + z first (vectorized), then add beta*A^T*y.
    #    So step2: x += z; then x += beta*A^T*y.
    #    We can do x += z in a separate loop before the i-loop.
    #    Then for beta*A^T*y, we can accumulate in registers for a block of j and write back to x.
    #    We'll use 4 ymm accumulators (16 doubles) and loop j by 16.
    #    For each j-block, zero accumulators, loop i, accumulate, then load x, add, store.
    #    This requires loading x and storing x for each j-block, but that's fine.

    # Let's restart step2 with this plan.

    jmp     step2_start

step2_done:
    jmp     step3_start

step2_start:
    # First: x = x + z (vectorized)
    movq    $0, %rax
    testq   %r12, %r12
    jle     step2_xz_done
step2_xz_loop:
    vmovupd (%rdx,%rax,8), %ymm0      # x
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0 # + z
    vmovupd %ymm0, (%rdx,%rax,8)       # store x
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      step2_xz_loop
step2_xz_done:
    # Remainder for x+z
    cmpq    %r12, %rax
    je      step2_aty_start
    movq    %rax, %r9
    subq    %r12, %r9
    negq    %r9
    cmpq    $4, %r9
    jae     step2_aty_start
    # handle 1,2,3 elements
    movsd   (%rdx,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    je      step2_aty_start
    movsd   (%rdx,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    je      step2_aty_start
    movsd   (%rdx,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax

step2_aty_start:
    # Now x += beta * A^T * y
    # Load beta
    movsd   24(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = beta

    # We'll process j in chunks of 16 (4 ymm registers)
    movq    $0, %rax          # j_base = 0
step2_jblock_loop:
    # Check if j_base >= n
    cmpq    %r12, %rax
    jae     step2_aty_done

    # Determine chunk size (up to 16)
    movq    %r12, %r9
    subq    %rax, %r9
    cmpq    $16, %r9
    jge     step2_chunk16
    # Less than 16 remaining, handle with scalar or masked? We'll do scalar for simplicity.
    jmp     step2_chunk_scalar

step2_chunk16:
    # Zero 4 accumulators
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    movq    $0, %rdi          # i = 0
step2_i_loop16:
    # Load y[i]
    movsd   (%rcx,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = y[i]
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = beta * y[i]

    # Load A[i][j_base : j_base+3]
    leaq    (%r13,%rdi,8), %r10       # row base
    vmovupd (%r10,%rax,8), %ymm2      # j_base+0..3
    vmovupd 32(%r10,%rax,8), %ymm3    # j_base+4..7
    vmovupd 64(%r10,%rax,8), %ymm8    # j_base+8..11
    vmovupd 96(%r10,%rax,8), %ymm9    # j_base+12..15

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step2_i_loop16

    # Now add accumulators to x[j_base : j_base+15]
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd  96(%rdx,%rax,8), %ymm7, %ymm7

    vmovupd %ymm4, (%rdx,%rax,8)
    vmovupd %ymm5, 32(%rdx,%rax,8)
    vmovupd %ymm6, 64(%rdx,%rax,8)
    vmovupd %ymm7, 96(%rdx,%rax,8)

    addq    $16, %rax
    jmp     step2_jblock_loop

step2_chunk_scalar:
    # Handle remaining 1-15 elements with scalar loop
    movq    %rax, %rdi
step2_scalar_j_loop:
    cmpq    %r12, %rdi
    jae     step2_aty_done
    # Compute t = beta * sum_i y[i] * A[i][rdi]
    movsd   24(%rsp), %xmm0     # beta
    xorpd   %xmm1, %xmm1        # accumulator
    movq    $0, %r9             # i = 0
step2_scalar_i_loop:
    movsd   (%rcx,%r9,8), %xmm2     # y[i]
    mulsd   %xmm0, %xmm2            # beta * y[i]
    leaq    (%r13,%r9,8), %r10      # row i
    mulsd   (%r10,%rdi,8), %xmm2    # * A[i][j]
    addsd   %xmm2, %xmm1
    incq    %r9
    cmpq    %r12, %r9
    jb      step2_scalar_i_loop
    # Add to x[j]
    addsd   (%rdx,%rdi,8), %xmm1
    movsd   %xmm1, (%rdx,%rdi,8)
    incq    %rdi
    jmp     step2_scalar_j_loop

step2_aty_done:

step3_start:
    # ---------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # ---------------------------------------------------------
    # Load alpha
    movsd   16(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = alpha

    testq   %r12, %r12
    jle     step3_done

    movq    $0, %rdi          # i = 0
step3_outer_loop:
    # Initialize accumulator for w[i] = w[i] + alpha * sum_j A[i][j] * x[j]
    # We'll compute dot product of row i of A with x, multiply by alpha, add to w[i].
    # Vectorize over j by 4.
    xorpd   %xmm1, %xmm1        # scalar accumulator for dot product
    # Use ymm accumulator for 4 elements at a time
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    $0, %rax          # j = 0
step3_inner_loop:
    # Load A[i][j:j+3]
    leaq    (%r13,%rdi,8), %r9        # row i base
    vmovupd (%r9,%rax,8), %ymm2       # A[i][j:j+3]
    # Load x[j:j+3]
    vmovupd (%rdx,%rax,8), %ymm3      # x[j:j+3]
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      step3_inner_loop

    # Horizontal sum of ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # Multiply by alpha
    mulsd   %xmm0, %xmm1

    # Add w[i]
    addsd   (%rsi,%rdi,8), %xmm1
    movsd   %xmm1, (%rsi,%rdi,8)

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step3_outer_loop

step3_done:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
