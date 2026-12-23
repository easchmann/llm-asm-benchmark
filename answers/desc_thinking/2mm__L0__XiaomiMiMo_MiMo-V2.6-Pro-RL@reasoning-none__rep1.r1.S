.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    // Stack layout (rbp negative):
    // -8  = ni
    // -16 = nj
    // -24 = nk
    // -32 = nl
    // -40 = A
    // -48 = B
    // -56 = C
    // -64 = D
    // -72 = tmp
    // -80 = alpha
    // -88 = beta

    // Save Arguments
    movq    %rdi, -8(%rbp)    // ni
    movq    %rsi, -16(%rbp)   // nj
    movq    %rdx, -24(%rbp)   // nk
    movq    %rcx, -32(%rbp)   // nl
    movq    %r8, -72(%rbp)    // tmp
    movq    %r9, -40(%rbp)    // A
    vmovsd  %xmm0, -80(%rbp)  // alpha
    vmovsd  %xmm1, -88(%rbp)  // beta

    movq    16(%rbp), %rax
    movq    %rax, -48(%rbp)   // B
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)   // C
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)   // D

    // ---------------- LOOP 1: tmp = alpha * A * B ----------------

    xorq    %r12, %r12        // i = 0
.L1loop_i:
    cmpq    -8(%rbp), %r12    // i < ni
    jge     .L1loop_i_end

    // Setup row pointers
    // A_row = A + i * nk
    movq    %r12, %rax
    imulq   -24(%rbp), %rax   // i * nk
    movq    -40(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = A_row

    // tmp_row = tmp + i * nj
    movq    %r12, %rax
    imulq   -16(%rbp), %rax   // i * nj
    movq    -72(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = tmp_row

    xorq    %r15, %r15        // j = 0
.L1loop_j:
    cmpq    -16(%rbp), %r15   // j < nj
    jge     .L1loop_j_end

    // B_col = B + j
    movq    -48(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &B[0,j]

    // Accumulator
    vpxor   %xmm5, %xmm5, %xmm5

    // Inner k loop
    xorq    %rcx, %rcx        // k = 0
.L1loop_k:
    cmpq    -24(%rbp), %rcx   // k < nk
    jge     .L1loop_k_end

    // Load A[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load B[k,j]
    movq    %rcx, %rdx
    imulq   -16(%rbp), %rdx   // k * nj
    vmovsd  (%rbx, %rdx, 8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rcx
    jmp     .L1loop_k
.L1loop_k_end:

    // Multiply by alpha and store
    vmovsd  -80(%rbp), %xmm7  // alpha
    vmulsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14, %r15, 8) // tmp[i,j]

    incq    %r15
    jmp     .L1loop_j
.L1loop_j_end:
    incq    %r12
    jmp     .L1loop_i
.L1loop_i_end:

    // ---------------- LOOP 2: D = beta * D + tmp * C ----------------

    xorq    %r12, %r12        // i = 0
.L2loop_i:
    cmpq    -8(%rbp), %r12    // i < ni
    jge     .L2loop_i_end

    // Setup row pointers
    // tmp_row = tmp + i * nj
    movq    %r12, %rax
    imulq   -16(%rbp), %rax
    movq    -72(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = tmp_row

    // D_row = D + i * nl
    movq    %r12, %rax
    imulq   -32(%rbp), %rax   // i * nl
    movq    -64(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = D_row

    xorq    %r15, %r15        // j = 0
.L2loop_j:
    cmpq    -32(%rbp), %r15   // j < nl
    jge     .L2loop_j_end

    // C_col = C + j
    movq    -56(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &C[0,j]

    // D[i,j] *= beta
    vmovsd  (%r14, %r15, 8), %xmm5
    vmovsd  -88(%rbp), %xmm7  // beta
    vmulsd  %xmm7, %xmm5, %xmm5

    // Inner k loop (dot product)
    xorq    %rcx, %rcx        // k = 0
.L2loop_k:
    cmpq    -16(%rbp), %rcx   // k < nj
    jge     .L2loop_k_end

    // Load tmp[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load C[k,j]
    movq    %rcx, %rdx
    imulq   -32(%rbp), %rdx   // k * nl
    vmovsd  (%rbx, %rdx, 8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rcx
    jmp     .L2loop_k
.L2loop_k_end:

    // Store D[i,j]
    vmovsd  %xmm5, (%r14, %r15, 8)

    incq    %r15
    jmp     .L2loop_j
.L2loop_j_end:
    incq    %r12
    jmp     .L2loop_i
.L2loop_i_end:

    // Epilogue
    xor     %eax, %eax
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
