.text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers (RBX, RBP, R12-R15)
    # 6 registers * 8 bytes = 48 bytes. Stack remains 16-byte aligned (entry RSP % 16 == 8).
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # Integer/Pointer args: RDI, RSI, RDX, RCX, R8, R9
    # FP args: XMM0, XMM1, ...
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # RCX = C, R8 = A, R9 = B

    movq    %rdi, %r15          # r15 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r12          # r12 = C
    movq    %r8,  %rbx          # rbx = A
    movq    %r9,  %rbp          # rbp = B

    # Broadcast alpha and beta to YMM registers (4 doubles each)
    vbroadcastsd    %xmm0, %ymm2      # ymm2 = alpha
    vbroadcastsd    %xmm1, %ymm3      # ymm3 = beta

    # Zero register (not strictly needed but good for clearing)
    vxorpd  %ymm4, %ymm4, %ymm4

    # Main loop: for i = 0 to ni-1
    xorq    %rdi, %rdi            # i = 0
.loop_i:
    cmpq    %r15, %rdi
    jge     .end_i

    # Calculate row pointers: A_row = A + i * nk, C_row = C + i * nj
    # Use RAX for temporary index calculations
    imulq   %r13, %rdi, %rax      # rax = i * nk
    leaq    (%rbx, %rax, 8), %r10     # r10 = A_row
    imulq   %r14, %rdi, %rax      # rax = i * nj
    leaq    (%r12, %rax, 8), %r11     # r11 = C_row

    # Loop j: for j = 0 to nj-1, step 4
    xorq    %rsi, %rsi            # j = 0
.loop_j:
    cmpq    %r14, %rsi
    jge     .end_j

    # Check if 4 elements fit (j + 4 <= nj)
    leaq    4(%rsi), %rax
    cmpq    %r14, %rax
    jg      .scalar_j_loop        # Handle remainder (1, 2, or 3 elements)

    # --- Vectorized Kernel (4 doubles) ---
    # Load C[i, j:j+4]
    vmovupd (%r11, %rsi, 8), %ymm0
    # C = beta * C
    vmulpd  %ymm3, %ymm0, %ymm0

    # Loop k: for k = 0 to nk-1
    xorq    %rcx, %rcx            # k = 0
.loop_k:
    cmpq    %r13, %rcx
    jge     .end_k

    # Load A[i, k] (scalar) and broadcast to YMM
    vmovsd  (%r10, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1     # ymm1 = A_ik

    # Load B[k, j:j+4] (vector)
    # B[k, j] = B + (k * nj + j) * 8
    imulq   %r14, %rcx, %rax      # rax = k * nj
    leaq    (%rbp, %rax, 8), %rax     # rax = B + k * nj * 8 (B_row)
    vmovupd (%rax, %rsi, 8), %ymm5  # ymm5 = B[k, j:j+4]

    # Accumulate: C += alpha * A_ik * B_kj
    vmulpd  %ymm1, %ymm5, %ymm5     # ymm5 = A_ik * B_kj
    vmulpd  %ymm2, %ymm5, %ymm5     # ymm5 = alpha * A_ik * B_kj
    vaddpd  %ymm5, %ymm0, %ymm0     # ymm0 += ...

    incq    %rcx
    jmp     .loop_k
.end_k:

    # Store result
    vmovupd %ymm0, (%r11, %rsi, 8)

    addq    $4, %rsi
    jmp     .loop_j

.scalar_j_loop:
    # Handle remaining 1, 2, 3 elements in row i
    cmpq    %r14, %rsi
    jge     .end_j

    # Load C[i, j] scalar
    vmovsd  (%r11, %rsi, 8), %xmm0
    # C = beta * C
    vmulsd  %xmm3, %xmm0, %xmm0     # xmm3 holds beta (low 64 bits of ymm3)

    xorq    %rcx, %rcx            # k = 0
.loop_k_scalar:
    cmpq    %r13, %rcx
    jge     .end_k_scalar

    # Load A[i, k]
    vmovsd  (%r10, %rcx, 8), %xmm4
    # Load B[k, j]
    imulq   %r14, %rcx, %rax
    leaq    (%rbp, %rax, 8), %rax
    vmovsd  (%rax, %rsi, 8), %xmm5

    # Accumulate: C += alpha * A_ik * B_kj
    vmulsd  %xmm4, %xmm5, %xmm5     # xmm5 = A_ik * B_kj
    vmulsd  %xmm2, %xmm5, %xmm5     # xmm5 = alpha * A_ik * B_kj (xmm2 holds alpha)
    vaddsd  %xmm5, %xmm0, %xmm0     # xmm0 += ...

    incq    %rcx
    jmp     .loop_k_scalar
.end_k_scalar:

    # Store scalar result
    vmovsd  %xmm0, (%r11, %rsi, 8)

    incq    %rsi
    jmp     .scalar_j_loop

.end_j:
    incq    %rdi
    jmp     .loop_i
.end_i:

    # Epilogue
    vzeroupper            # Clear upper YMM state for legacy SSE code compatibility
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
