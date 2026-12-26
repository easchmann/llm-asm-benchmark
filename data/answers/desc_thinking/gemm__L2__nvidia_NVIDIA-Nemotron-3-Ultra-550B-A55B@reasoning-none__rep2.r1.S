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

    # Save arguments from registers
    movq %rdi, %r15       # ni
    movq %rsi, %r14       # nj
    movq %rdx, %r13       # nk
    # alpha in %rcx (passed by value)
    # beta  in %r8  (passed by value)
    # C     in %r9
    movq 8(%rbp), %r12    # A (1st stack arg)
    movq 16(%rbp), %rbx   # B (2nd stack arg)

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

    # Loop over j (columns of B and C), step 4
    xorq %rcx, %rcx                 # j = 0
.L_j_loop:
    cmpq %r14, %rcx
    jge .L_j_end

    # Compute address of C[i*nj + j]
    movq %rax, %rdx
    imulq %r14, %rdx                # rdx = i*nj
    addq %rcx, %rdx                 # rdx = i*nj + j
    leaq (%r9,%rdx,8), %rdi         # rdi = &C[i*nj + j]

    # Check if we can do a full vector (4 doubles) load/store
    movq %r14, %rdx
    subq %rcx, %rdx                 # rdx = nj - j
    cmpq $4, %rdx
    jl .L_scalar_j                  # If less than 4 elements remaining, handle scalar

    # Vector path (4 doubles)
    vmovupd (%rdi), %ymm2           # ymm2 = C[i*nj + j : j+3]
    vmulpd %ymm1, %ymm2, %ymm2      # ymm2 = beta * C
    vxorpd %ymm3, %ymm3, %ymm3      # ymm3 = 0 (accumulator)

    xorq %rsi, %rsi                 # k = 0
.L_k_loop_vec:
    cmpq %r13, %rsi
    jge .L_k_end_vec

    # Load A[i*nk + k] (scalar) and broadcast
    movq %rax, %rdx
    imulq %r13, %rdx                # rdx = i*nk
    addq %rsi, %rdx                 # rdx = i*nk + k
    vmovsd (%r12,%rdx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k*nj + j] (4 doubles)
    movq %rsi, %rdx
    imulq %r14, %rdx                # rdx = k*nj
    addq %rcx, %rdx                 # rdx = k*nj + j
    vmovupd (%rbx,%rdx,8), %ymm5

    vfmadd231pd %ymm4, %ymm5, %ymm3 # ymm3 += ymm4 * ymm5

    incq %rsi
    jmp .L_k_loop_vec

.L_k_end_vec:
    vmulpd %ymm0, %ymm3, %ymm3      # ymm3 = alpha * (A*B)
    vaddpd %ymm2, %ymm3, %ymm3      # ymm3 += beta*C
    vmovupd %ymm3, (%rdi)           # Store 4 doubles

    addq $4, %rcx
    jmp .L_j_loop

.L_scalar_j:
    # Scalar path for remainder columns (nj - j < 4)
    movq %rax, %rdx
    imulq %r13, %rdx                # rdx = i*nk
    # We will compute C[i*nj + j] for a single j
    vmovsd (%rdi), %xmm2            # Load C[i*nj + j]
    vmulsd %xmm1, %xmm2, %xmm2      # xmm2 = beta * C
    vxorpd %xmm3, %xmm3, %xmm3      # xmm3 = 0

    xorq %rsi, %rsi                 # k = 0
.L_k_loop_scalar:
    cmpq %r13, %rsi
    jge .L_k_end_scalar

    # A[i*nk + k]
    movq %rsi, %rdx
    addq %rax, %rdx                 # rdx = i*nk + k (since rdx was i*nk)
    vmovsd (%r12,%rdx,8), %xmm4

    # B[k*nj + j]
    movq %rsi, %rdx
    imulq %r14, %rdx                # rdx = k*nj
    addq %rcx, %rdx                 # rdx = k*nj + j
    vmovsd (%rbx,%rdx,8), %xmm5

    vfmadd231sd %xmm4, %xmm5, %xmm3 # xmm3 += xmm4 * xmm5

    incq %rsi
    jmp .L_k_loop_scalar

.L_k_end_scalar:
    vmulsd %xmm0, %xmm3, %xmm3      # xmm3 = alpha * (A*B)
    vaddsd %xmm2, %xmm3, %xmm3      # xmm3 += beta*C
    vmovsd %xmm3, (%rdi)            # Store scalar

    incq %rcx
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
