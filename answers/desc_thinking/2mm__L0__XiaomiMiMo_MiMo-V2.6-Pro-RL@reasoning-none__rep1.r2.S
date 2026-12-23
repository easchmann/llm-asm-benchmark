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

    // Stack layout after all pushes (rbp offsets):
    // -8  = saved rbx (pushed)
    // -16 = saved r12 (pushed)
    // -24 = saved r13 (pushed)
    // -32 = saved r14 (pushed)
    // -40 = saved r15 (pushed)
    // Allocated below by subq:
    // -48 = ni
    // -56 = nj
    // -64 = nk
    // -72 = nl
    // -80 = A
    // -88 = B
    // -96 = C
    // -104 = D
    // -112 = tmp
    // -120 = alpha
    // -128 = beta

    subq    $128, %rsp

    // Save Arguments
    movq    %rdi, -48(%rbp)   // ni
    movq    %rsi, -56(%rbp)   // nj
    movq    %rdx, -64(%rbp)   // nk
    movq    %rcx, -72(%rbp)   // nl
    movq    %r8, -112(%rbp)   // tmp
    movq    %r9, -80(%rbp)    // A
    vmovsd  %xmm0, -120(%rbp) // alpha
    vmovsd  %xmm1, -128(%rbp) // beta

    movq    16(%rbp), %rax
    movq    %rax, -88(%rbp)   // B
    movq    24(%rbp), %rax
    movq    %rax, -96(%rbp)   // C
    movq    32(%rbp), %rax
    movq    %rax, -104(%rbp)  // D

    // ---------------- LOOP 1: tmp = alpha * A * B ----------------

    xorq    %r12, %r12        // i = 0
.L1loop_i:
    cmpq    -48(%rbp), %r12   // i < ni
    jge     .L1loop_i_end

    // Setup row pointers
    movq    %r12, %rax
    imulq   -64(%rbp), %rax   // i * nk
    movq    -80(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = A_row

    movq    %r12, %rax
    imulq   -56(%rbp), %rax   // i * nj
    movq    -112(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = tmp_row

    xorq    %r15, %r15        // j = 0
.L1loop_j:
    cmpq    -56(%rbp), %r15   // j < nj
    jge     .L1loop_j_end

    // B_col = B + j
    movq    -88(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &B[0,j]

    // Accumulator
    vpxor   %xmm5, %xmm5, %xmm5

    // Inner k loop
    xorq    %rcx, %rcx        // k = 0
.L1loop_k:
    cmpq    -64(%rbp), %rcx   // k < nk
    jge     .L1loop_k_end

    // Load A[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load B[k,j]
    movq    %rcx, %rdx
    imulq   -56(%rbp), %rdx   // k * nj
    vmovsd  (%rbx, %rdx, 8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rcx
    jmp     .L1loop_k
.L1loop_k_end:

    // Multiply by alpha and store
    vmovsd  -120(%rbp), %xmm7 // alpha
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
    cmpq    -48(%rbp), %r12   // i < ni
    jge     .L2loop_i_end

    // Setup row pointers
    movq    %r12, %rax
    imulq   -56(%rbp), %rax   // i * nj
    movq    -112(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = tmp_row

    movq    %r12, %rax
    imulq   -72(%rbp), %rax   // i * nl
    movq    -104(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = D_row

    xorq    %r15, %r15        // j = 0
.L2loop_j:
    cmpq    -72(%rbp), %r15   // j < nl
    jge     .L2loop_j_end

    // C_col = C + j
    movq    -96(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &C[0,j]

    // D[i,j] *= beta
    vmovsd  (%r14, %r15, 8), %xmm5
    vmovsd  -128(%rbp), %xmm7 // beta
    vmulsd  %xmm7, %xmm5, %xmm5

    // Inner k loop (dot product)
    xorq    %rcx, %rcx        // k = 0
.L2loop_k:
    cmpq    -56(%rbp), %rcx   // k < nj
    jge     .L2loop_k_end

    // Load tmp[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load C[k,j]
    movq    %rcx, %rdx
    imulq   -72(%rbp), %rdx   // k * nl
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
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
