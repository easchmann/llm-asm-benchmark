.section .text
.globl gemm
.type gemm, @function
gemm:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments (System V ABI):
    // RDI=ni, RSI=nj, RDX=nk, XMM0=alpha, XMM1=beta, RCX=C, R8=A, R9=B
    movq %rdi, %r13       // r13 = ni
    movq %rsi, %r14       // r14 = nj
    movq %rdx, %r12       // r12 = nk
    movq %rcx, %r15       // r15 = C
    movq %r8, %rbx        // rbx = A
    movq %r9, %rbp        // rbp = B

    // Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm3   // ymm3 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm4   // ymm4 = [beta, beta, beta, beta]

    // ============================================================
    // Pass 1: Scale C by beta (C = beta * C)
    // ============================================================
    xorq %r10, %r10               // i = 0
.scale_i_loop:
    cmpq %r13, %r10
    jge .scale_done

    // Base address of C row i: C + i * nj
    movq %r10, %rax
    imulq %r14, %rax              // rax = i * nj
    addq %r15, %rax               // rax = &C[i][0]

    xorq %r11, %r11               // j = 0
.scale_j_loop:
    // Check if at least 4 elements remain
    leaq 4(%r11), %rcx
    cmpq %r14, %rcx
    jg .scale_remainder

    // Vectorized: 4 doubles
    vmovupd (%rax,%r11,8), %ymm0      // load C[i][j..j+3]
    vmulpd %ymm4, %ymm0, %ymm0        // *= beta
    vmovupd %ymm0, (%rax,%r11,8)      // store
    addq $4, %r11
    jmp .scale_j_loop

.scale_remainder:
    // Handle remaining 1, 2, or 3 elements with a loop
    cmpq %r14, %r11
    jge .scale_next_i

.scale_scalar:
    vmovsd (%rax,%r11,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0        // xmm1 = beta (original argument)
    vmovsd %xmm0, (%rax,%r11,8)
    incq %r11
    cmpq %r14, %r11
    jl .scale_scalar

.scale_next_i:
    incq %r10
    jmp .scale_i_loop

.scale_done:

    // ============================================================
    // Pass 2: Accumulate alpha * A * B (C += alpha * A * B)
    // Loop order: i, k, j (vectorized over j)
    // ============================================================
    xorq %r10, %r10               // i = 0
.accum_i_loop:
    cmpq %r13, %r10
    jge .accum_done

    // Base address of C row i: C + i * nj
    movq %r10, %rax
    imulq %r14, %rax
    addq %r15, %rax               // rax = &C[i][0]

    // Base address of A row i: A + i * nk
    movq %r10, %rcx
    imulq %r12, %rcx
    addq %rbx, %rcx               // rcx = &A[i][0]

    xorq %r11, %r11               // k = 0
.accum_k_loop:
    cmpq %r12, %r11
    jge .accum_next_i

    // Load A[i][k] and compute alpha * A[i][k] broadcast to YMM0
    vmovsd (%rcx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0    // ymm0 = alpha * A[i][k] (broadcast to 4 lanes)

    // Base address of B row k: B + k * nj
    movq %r11, %rdx
    imulq %r14, %rdx
    addq %rbp, %rdx               // rdx = &B[k][0]

    xorq %r8, %r8                 // j = 0
.accum_j_loop:
    // Check if at least 4 elements remain
    leaq 4(%r8), %r9
    cmpq %r14, %r9
    jg .accum_remainder

    // Vectorized: 4 doubles
    vmovupd (%rdx,%r8,8), %ymm1       // load B[k][j..j+3]
    vmovupd (%rax,%r8,8), %ymm2       // load C[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1        // ymm1 = (alpha*A[i][k]) * B[k][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2        // ymm2 = C + alpha*A*B
    vmovupd %ymm2, (%rax,%r8,8)       // store C
    addq $4, %r8
    jmp .accum_j_loop

.accum_remainder:
    // Handle remaining 1, 2, or 3 elements with a loop
    cmpq %r14, %r8
    jge .accum_next_k

.accum_scalar:
    vmovsd (%rdx,%r8,8), %xmm1        // load B[k][j]
    vmovsd (%rax,%r8,8), %xmm2        // load C[i][j]
    vmulsd %xmm0, %xmm1, %xmm1        // xmm1 = (alpha*A[i][k]) * B[k][j]
    vaddsd %xmm1, %xmm2, %xmm2        // xmm2 = C + alpha*A*B
    vmovsd %xmm2, (%rax,%r8,8)        // store C
    incq %r8
    cmpq %r14, %r8
    jl .accum_scalar

.accum_next_k:
    incq %r11
    jmp .accum_k_loop

.accum_next_i:
    incq %r10
    jmp .accum_i_loop

.accum_done:

    // Clean up AVX state
    vzeroupper

    // Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
