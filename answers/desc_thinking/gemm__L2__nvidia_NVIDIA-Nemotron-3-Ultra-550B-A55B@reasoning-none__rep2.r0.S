.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment:
    # %rdi = ni (rows of A, C)
    # %rsi = nj (cols of B, C)
    # %rdx = nk (cols of A, rows of B)
    # %rcx = alpha
    # %r8  = beta
    # %r9  = C (output matrix)
    # Stack: [A] [B]

    movq %rdi, %r15       # ni
    movq %rsi, %r14       # nj
    movq %rdx, %r13       # nk
    movq 8(%rbp), %r12    # A
    movq 16(%rbp), %rbx   # B

    # Broadcast alpha and beta to YMM registers
    vmovsd (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha
    vmovsd (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = beta

    # Main loop over i (rows of A and C)
    xorq %rax, %rax                 # i = 0
.L_i_loop:
    cmpq %r15, %rax
    jge .L_i_end

    # Pointer to C[i, :]
    leaq (%r9,%rax,8), %rdi         # C + i*nj (but nj not used here, byte offset)
    # Actually, C is row-major: C[i*nj + j]. Since we process 4 doubles at a time,
    # byte offset = (i*nj + j)*8. We'll compute base per i.

    # Loop over j (columns of B and C), step 4
    xorq %rcx, %rcx                 # j = 0
.L_j_loop:
    cmpq %r14, %rcx
    jge .L_j_end

    # Compute address of C[i*nj + j]
    # We need i*nj. Since nj in r14, i in rax.
    # Use imul for i*nj (64-bit).
    movq %rax, %rdx
    imulq %r14, %rdx                # rdx = i*nj
    addq %rcx, %rdx                 # rdx = i*nj + j
    leaq (%r9,%rdx,8), %rdi         # rdi = &C[i*nj + j]

    # Load 4 elements of C (since 256-bit = 4 doubles)
    vmovupd (%rdi), %ymm2           # ymm2 = C[i*nj + j : j+3]
    vmulpd %ymm1, %ymm2, %ymm2      # ymm2 = beta * C

    # Initialize accumulator to zero
    vxorpd %ymm3, %ymm3, %ymm3      # ymm3 = 0 (accumulator for AB)

    # Loop over k (columns of A, rows of B)
    xorq %rsi, %rsi                 # k = 0
.L_k_loop:
    cmpq %r13, %rsi
    jge .L_k_end

    # A[i*nk + k] : scalar, broadcast to ymm
    movq %rax, %rdx
    imulq %r13, %rdx                # rdx = i*nk
    addq %rsi, %rdx                 # rdx = i*nk + k
    vmovsd (%r12,%rdx,8), %xmm4     # load A[i*nk + k]
    vbroadcastsd %xmm4, %ymm4       # ymm4 = broadcast(A_ik)

    # B[k*nj + j] : 4 elements (vector load)
    movq %rsi, %rdx
    imulq %r14, %rdx                # rdx = k*nj
    addq %rcx, %rdx                 # rdx = k*nj + j
    vmovupd (%rbx,%rdx,8), %ymm5    # load 4 elements of B[k*nj + j]

    # Multiply and accumulate: ymm3 += ymm4 * ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    incq %rsi
    jmp .L_k_loop

.L_k_end:
    # Multiply accumulator by alpha
    vmulpd %ymm0, %ymm3, %ymm3      # ymm3 = alpha * (A*B)

    # Add beta*C
    vaddpd %ymm2, %ymm3, %ymm3      # ymm3 = alpha*AB + beta*C

    # Store to C
    vmovupd %ymm3, (%rdi)

    addq $4, %rcx
    jmp .L_j_loop

.L_j_end:
    incq %rax
    jmp .L_i_loop

.L_i_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
