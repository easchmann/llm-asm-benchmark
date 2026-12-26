.section .rodata
.align 16
mask_low:
    .quad 0xffffffffffffffff, 0x00000000ffffffff
.align 16
mask_diag:
    .quad 0x00000000ffffffff, 0x0000000000000000

.text
.align 16
.globl syrk
.type syrk, @function
syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    .cfi_def_cfa_offset 48

    movq %rdi, %r8          # n
    movq %rsi, %r9          # m
    movq %rdx, %r10         # C
    movq %rcx, %r11         # A
    vmovsd %xmm0, %xmm1     # alpha
    vmovsd %xmm1, %xmm2     # beta

    vmovsd (%rsp), %xmm0    # dummy load to align stack? No, just prepare
    vxorpd %xmm0, %xmm0, %xmm0 # zero

    # Broadcast alpha to ymm3, beta to ymm4
    vbroadcastsd %xmm1, %ymm3
    vbroadcastsd %xmm2, %ymm4

    movq %r8, %rax          # n
    testq %rax, %rax
    jle .Lend

    movq $0, %r12           # i = 0

.Louter_i:
    movq %r12, %r13         # j = 0
    leaq (%r10, %r12, 8), %r14  # C + i*n*8? No, row i starts at C + i*n
    # Actually C is n x n, row i at C + i*n
    leaq (%r10, %r12, 8), %r14  # Wait: C + i*n*8? %r10 is double*, so index i*n => byte offset i*n*8
    # Better: compute row pointer once
    leaq (%r11, %r12, 8), %r15  # A + i*m*8

    # We'll process j from 0 to i inclusive
    # For vectorization, process j in chunks of 4
    movq %r12, %rax
    addq $3, %rax
    shrq $2, %rax           # num_vectors = (i+4)/4? Actually number of full vectors: (i+1)/4
    testq %rax, %rax
    jz .Lscalar_loop

    # Vector loop over j vectors
    movq $0, %rbx           # vec_idx = 0
.Lvec_loop_j:
    # Compute dot product of A[i,:] and A[j,:] for 4 j's
    # Load 4 j row pointers
    movq %rbx, %rcx
    shlq $2, %rcx           # j_base = vec_idx * 4
    leaq (%r11, %rcx, 8), %rdx  # A + j_base * m * 8? No, A is row-major, row j at A + j*m
    # Actually A + j*m, so for j = j_base + k, row at A + (j_base+k)*m
    # We'll load 4 rows of A for these j's
    # But we need to compute dot product with row i (in %r15)
    # This is complex. Alternative: standard SYRK loops.

    # Let's rethink: Standard SYRK is C[i,j] += alpha * sum_k A[i,k]*A[j,k]
    # We can vectorize over k (columns of A).
    # For each i, j <= i, we compute dot product.
    # Better: Loop over k in chunks of 4, accumulate dot products for multiple j.
    # But j loop is inner? Usually SYRK is i, j, k or i, k, j.
    # Given n x n C, n x m A.
    # We'll do: for i in 0..n-1:
    #             for j in 0..i:
    #                 dot = 0
    #                 for k in 0..m-1:
    #                     dot += A[i,k] * A[j,k]
    #                 C[i,j] = alpha*dot + beta*C[i,j]
    # This is what the C code does.
    # We can vectorize the k loop for a fixed i,j.
    # Or vectorize over j for fixed i,k.
    # Since we need to update lower triangle, vectorizing over j for fixed i is good.
    # For a fixed i, we compute C[i, j] for j=0..i.
    # We can process 4 j's at a time.
    # For each k, load A[i,k] (broadcast), load 4 A[j,k] for j=j0..j0+3, multiply, accumulate.
    # This requires loading 4 contiguous elements from different rows (A[j,k] for 4 j's). Not contiguous in memory.
    # So gather? No AVX2 gather for double? AVX2 has vgatherdpd but slow.
    # Better: vectorize over k. For each i,j, loop k by 4.
    # Since m can be large, vectorizing k loop is good.
    # We'll do scalar i, scalar j, vector k.
    # But we have many j's for each i. We can do 4 j's at a time with vector k loop.
    # For 4 j's, we keep 4 accumulators in ymm registers.
    # For each k chunk, load A[i, k:k+4] (ymm), load A[j0, k:k+4], A[j1, k:k+4], A[j2, k:k+4], A[j3, k:k+4] (4 ymm loads).
    # Multiply each with broadcast of A[i,k] elements? Actually A[i, k:k+4] is 4 elements.
    # We want dot product: sum_k A[i,k] * A[j,k]. For 4 j's, we can do:
    # Load A_i_chunk = A[i, k:k+4] (ymm)
    # For each j in 0..3: load A_j_chunk = A[j, k:k+4] (ymm)
    # Multiply A_i_chunk * A_j_chunk -> ymm
    # Add to accumulator for that j.
    # This is 4 ymm loads per k chunk for the 4 j's, plus 1 load for A_i.
    # Good if m is large.
    # We'll implement this.

    jmp .Lsetup_j_loop

.Lscalar_loop:
    # Handle remaining j < 4 with scalar
    # ...

    # This is getting too long. Let's write a simpler but efficient version:
    # Use scalar i, j loops, but vectorize k loop with 4 doubles.
    # For each i, j <= i:
    #   vxorpd ymm0, ymm0, ymm0
    #   for k=0; k<m; k+=4:
    #       vmovupd A[i*m + k], ymm1
    #       vmovupd A[j*m + k], ymm2
    #       vmulpd ymm1, ymm2, ymm1
    #       vaddpd ymm1, ymm0, ymm0
    #   horizontal add ymm0 -> scalar dot
    #   C[i,j] = alpha*dot + beta*C[i,j]
    # This is straightforward and vectorizes the inner loop.
    # Since m can be large, this is good.
    # We'll implement this.

    # Let's restart the implementation with this strategy.

    # Registers:
    # r8 = n, r9 = m, r10 = C, r11 = A
    # xmm3 = alpha, xmm4 = beta
    # r12 = i, r13 = j

    # We'll use ymm0-ymm5 for computation.

    # Outer loop i
    movq $0, %r12
.Loop_i:
    cmpq %r8, %r12
    jge .Lend

    # Inner loop j = 0 .. i
    movq $0, %r13
.Loop_j:
    cmpq %r12, %r13
    jg .Lnext_i

    # Compute dot product of row i and row j of A
    vxorpd %ymm0, %ymm0, %ymm0        # accumulator
    movq $0, %rax                     # k = 0
    movq %r9, %rcx                    # m
    leaq (%r11, %r12, 8), %rdi        # A + i*m (but need *m? Wait: A is n x m, row i at A + i*m)
    # Actually A pointer is r11. Row i starts at r11 + i*m*8. But we have m in r9.
    # Let's compute row pointers:
    movq %r12, %rdx
    imulq %r9, %rdx                   # i*m
    leaq (%r11, %rdx, 8), %rdi        # A_i = A + i*m*8

    movq %r13, %rdx
    imulq %r9, %rdx                   # j*m
    leaq (%r11, %rdx, 8), %rsi        # A_j = A + j*m*8

.Loop_k_vec:
    cmpq %rcx, %rax
    jge .Lk_remainder
    vmovupd (%rdi, %rax, 8), %ymm1    # load 4 doubles from A_i
    vmovupd (%rsi, %rax, 8), %ymm2    # load 4 doubles from A_j
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rax
    jmp .Loop_k_vec

.Lk_remainder:
    # scalar remainder for k
    vxorpd %xmm1, %xmm1, %xmm1        # scalar accumulator
.Loop_k_scalar:
    cmpq %r9, %rax
    jge .Lk_done
    vmovsd (%rdi, %rax, 8), %xmm2
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Loop_k_scalar

.Lk_done:
    # Horizontal add ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] has sum of 4
    vaddsd %xmm1, %xmm0, %xmm0        # add scalar remainder

    # Now xmm0 has dot product
    vmulsd %xmm3, %xmm0, %xmm0        # alpha * dot (alpha in xmm3)
    # Load C[i,j]
    movq %r12, %rdx
    imulq %r8, %rdx                   # i*n
    addq %r13, %rdx                   # + j
    vmovsd (%r10, %rdx, 8), %xmm1     # C[i,j]
    vmulsd %xmm4, %xmm1, %xmm1        # beta * C[i,j]
    vaddsd %xmm1, %xmm0, %xmm0        # result
    vmovsd %xmm0, (%r10, %rdx, 8)     # store

    incq %r13
    jmp .Loop_j

.Lnext_i:
    incq %r12
    jmp .Loop_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
