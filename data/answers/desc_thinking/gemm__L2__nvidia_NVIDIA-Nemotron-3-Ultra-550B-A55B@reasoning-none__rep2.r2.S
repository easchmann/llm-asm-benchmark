.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments from registers (System V AMD64 ABI)
    # RDI=ni, RSI=nj, RDX=nk, RCX=alpha, R8=beta, R9=C
    movq %rdi, %r15       # r15 = ni
    movq %rsi, %r14       # r14 = nj
    movq %rdx, %r13       # r13 = nk
    movq %rcx, %r12       # r12 = &alpha
    movq %r8, %r11        # r11 = &beta
    movq %r9, %r10        # r10 = C

    # Stack arguments: A at 16(%rbp), B at 24(%rbp)
    movq 16(%rbp), %r9    # r9 = A
    movq 24(%rbp), %r8    # r8 = B

    # Broadcast alpha and beta to vector registers
    vmovsd (%r12), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (4 copies)
    vmovsd (%r11), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = beta (4 copies)

    # Main loop over i (rows of A and C)
    xorq %rax, %rax                 # rax = i = 0
.L_i_loop:
    cmpq %r15, %rax
    jge .L_i_end

    # Loop over j (columns of B and C), step 4
    xorq %rcx, %rcx                 # rcx = j = 0
.L_j_loop:
    cmpq %r14, %rcx
    jge .L_j_end

    # Address of C[i*nj + j]
    movq %rax, %rdx
    imulq %r14, %rdx                # rdx = i * nj
    addq %rcx, %rdx                 # rdx = i*nj + j
    leaq (%r10,%rdx,8), %rdi        # rdi = &C[i*nj + j]

    # Remaining columns in this row
    movq %r14, %rdx
    subq %rcx, %rdx                 # rdx = nj - j
    cmpq $4, %rdx
    jl .L_scalar_j                  # If < 4 remaining, scalar cleanup

    # --- Vector path (4 doubles) ---
    vmovupd (%rdi), %ymm2           # Load C[i*nj + j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm2      # ymm2 = beta * C
    vxorpd %ymm3, %ymm3, %ymm3      # ymm3 = accumulator = 0

    xorq %rsi, %rsi                 # rsi = k = 0
.L_k_loop_vec:
    cmpq %r13, %rsi
    jge .L_k_end_vec

    # Load A[i*nk + k] (scalar) and broadcast to ymm4
    movq %rax, %rdx
    imulq %r13, %rdx                # rdx = i * nk
    addq %rsi, %rdx                 # rdx = i*nk + k
    vmovsd (%r9,%rdx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k*nj + j] (4 doubles)
    movq %rsi, %rdx
    imulq %r14, %rdx                # rdx = k * nj
    addq %rcx, %rdx                 # rdx = k*nj + j
    vmovupd (%r8,%rdx,8), %ymm5

    # FMA: ymm3 += ymm4 * ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    incq %rsi
    jmp .L_k_loop_vec

.L_k_end_vec:
    vmulpd %ymm0, %ymm3, %ymm3      # ymm3 = alpha * (A*B)
    vaddpd %ymm2, %ymm3, %ymm3      # ymm3 += beta*C
    vmovupd %ymm3, (%rdi)           # Store 4 doubles

    addq $4, %rcx
    jmp .L_j_loop

.L_scalar_j:
    # --- Scalar path for remainder columns (1, 2, or 3) ---
    vmovsd (%rdi), %xmm2            # Load C[i*nj + j]
    vmulsd %xmm1, %xmm2, %xmm2      # xmm2 = beta * C
    vxorpd %xmm3, %xmm3, %xmm3      # xmm3 = accumulator = 0

    xorq %rsi, %rsi                 # rsi = k = 0
.L_k_loop_scalar:
    cmpq %r13, %rsi
    jge .L_k_end_scalar

    # Load A[i*nk + k]
    movq %rax, %rdx
    imulq %r13, %rdx                # rdx = i * nk
    addq %rsi, %rdx                 # rdx = i*nk + k
    vmovsd (%r9,%rdx,8), %xmm4

    # Load B[k*nj + j]
    movq %rsi, %rdx
    imulq %r14, %rdx                # rdx = k * nj
    addq %rcx, %rdx                 # rdx = k*nj + j
    vmovsd (%r8,%rdx,8), %xmm5

    # FMA: xmm3 += xmm4 * xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm3

    incq %rsi
    jmp .L_k_loop_scalar

.L_k_end_scalar:
    vmulsd %xmm0, %xmm3, %xmm3      # xmm3 = alpha * (A*B)
    vaddsd %xmm2, %xmm3, %xmm3      # xmm3 += beta*C
    vmovsd %xmm3, (%rdi)            # Store result

    incq %rcx
    jmp .L_j_loop

.L_j_end:
    incq %rax
    jmp .L_i_loop

.L_i_end:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
