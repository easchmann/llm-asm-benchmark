.globl gemver
.type gemver, @function
gemver:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Move arguments to callee-saved registers
    // RDI = n, RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    // XMM0 = alpha, XMM1 = beta
    movq    %rdi, %rbx          // n
    movq    %rsi, %r12          // A
    movq    %rdx, %r13          // u1
    movq    %rcx, %r14          // v1
    movq    %r8,  %r15          // u2
    movq    %r9,  %rbp          // v2

    // Load remaining pointers from stack (after 6 pushes, offsets +48 for return address)
    movq    56(%rsp), %rdi      // w
    movq    64(%rsp), %rsi      // x
    movq    72(%rsp), %rdx      // y
    movq    80(%rsp), %rcx      // z

    // alpha in %xmm0, beta in %xmm1 (preserved)

    // Compute vector loop limit (largest multiple of 4 <= n)
    movq    %rbx, %r10
    andq    $-4, %r10           // %r10 = n & ~3

    //=====================================================================
    // Step 1: A += u1 * v1^T + u2 * v2^T
    //=====================================================================
    xorq    %r8, %r8            // i = 0
.Li_loop1:
    // Row base address: A + i * n * 8
    movq    %r8, %rax
    imulq   %rbx, %rax
    salq    $3, %rax
    addq    %r12, %rax          // %rax = &A[i*n]

    // Broadcast u1[i] and u2[i] to YMM registers
    vmovsd  (%r13,%r8,8), %xmm2 // u1[i]
    vmovsd  (%r15,%r8,8), %xmm3 // u2[i]
    vbroadcastsd %xmm2, %ymm2   // ymm2 = u1[i] x4
    vbroadcastsd %xmm3, %ymm3   // ymm3 = u2[i] x4

    xorq    %r9, %r9            // j = 0
    jmp     .Lj_loop1_vec_check
.Lj_loop1_vec:
    vmovupd (%r14,%r9,8), %ymm4 // v1[j:j+3]
    vmovupd (%rbp,%r9,8), %ymm5 // v2[j:j+3]
    vmovupd (%rax,%r9,8), %ymm6 // A[i*n+j]

    vmulpd  %ymm4, %ymm2, %ymm7 // u1[i]*v1
    vmulpd  %ymm5, %ymm3, %ymm8 // u2[i]*v2
    vaddpd  %ymm8, %ymm7, %ymm7 // sum
    vaddpd  %ymm7, %ymm6, %ymm6 // A += sum
    vmovupd %ymm6, (%rax,%r9,8) // store

    addq    $4, %r9
.Lj_loop1_vec_check:
    cmpq    %r10, %r9
    jl      .Lj_loop1_vec

    // Scalar remainder for j
    cmpq    %rbx, %r9
    jge     .Li_loop1_inc
.Lj_loop1_scalar:
    vmovsd  (%r14,%r9,8), %xmm4 // v1[j]
    vmovsd  (%rbp,%r9,8), %xmm5 // v2[j]
    vmulsd  %xmm2, %xmm4, %xmm4 // u1[i]*v1[j]
    vmulsd  %xmm3, %xmm5, %xmm5 // u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4 // sum
    vmovsd  (%rax,%r9,8), %xmm6 // load A
    vaddsd  %xmm4, %xmm6, %xmm6 // add
    vmovsd  %xmm6, (%rax,%r9,8) // store
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lj_loop1_scalar

.Li_loop1_inc:
    incq    %r8
    cmpq    %rbx, %r8
    jl      .Li_loop1

    //=====================================================================
    // Step 2: x += beta * A^T * y
    //=====================================================================
    xorq    %r8, %r8            // j = 0
.Lj_loop2:
    // Row base for row j: A + j * n * 8
    movq    %r8, %rax
    imulq   %rbx, %rax
    salq    $3, %rax
    addq    %r12, %rax          // %rax = &A[j*n]

    // beta * y[j] broadcast
    vmovsd  (%rdx,%r8,8), %xmm2 // y[j]
    vmulsd  %xmm1, %xmm2, %xmm2 // beta * y[j]
    vbroadcastsd %xmm2, %ymm2   // broadcast

    xorq    %r9, %r9            // i = 0
    jmp     .Li_loop2_vec_check
.Li_loop2_vec:
    vmovupd (%rax,%r9,8), %ymm3 // A[j*n+i]
    vmovupd (%rsi,%r9,8), %ymm4 // x[i]
    vmulpd  %ymm3, %ymm2, %ymm5 // A * beta*y[j]
    vaddpd  %ymm5, %ymm4, %ymm4 // x +=
    vmovupd %ymm4, (%rsi,%r9,8) // store
    addq    $4, %r9
.Li_loop2_vec_check:
    cmpq    %r10, %r9
    jl      .Li_loop2_vec

    // Scalar remainder for i
    cmpq    %rbx, %r9
    jge     .Lj_loop2_inc
.Li_loop2_scalar:
    vmovsd  (%rax,%r9,8), %xmm3 // A[j*n+i]
    vmovsd  (%rsi,%r9,8), %xmm4 // x[i]
    vmulsd  %xmm2, %xmm3, %xmm3 // beta*y[j] * A
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Li_loop2_scalar

.Lj_loop2_inc:
    incq    %r8
    cmpq    %rbx, %r8
    jl      .Lj_loop2

    //=====================================================================
    // Step 3: x += z
    //=====================================================================
    // Use ymm2/ymm3 and xmm2/xmm3 to avoid clobbering alpha (xmm0) and beta (xmm1)
    xorq    %r8, %r8
    jmp     .Loop3_vec_check
.Loop3_vec:
    vmovupd (%rsi,%r8,8), %ymm2
    vmovupd (%rcx,%r8,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r8,8)
    addq    $4, %r8
.Loop3_vec_check:
    cmpq    %r10, %r8
    jl      .Loop3_vec

    cmpq    %rbx, %r8
    jge     .Step4
.Loop3_scalar:
    vmovsd  (%rsi,%r8,8), %xmm2
    vmovsd  (%rcx,%r8,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r8,8)
    incq    %r8
    cmpq    %rbx, %r8
    jl      .Loop3_scalar

    //=====================================================================
    // Step 4: w += alpha * A * x
    //=====================================================================
.Step4:
    xorq    %r8, %r8            // i = 0
.Li_loop4:
    // Row base for row i
    movq    %r8, %rax
    imulq   %rbx, %rax
    salq    $3, %rax
    addq    %r12, %rax          // %rax = &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2 // vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6 // scalar accumulator for remainder

    xorq    %r9, %r9            // j = 0
    jmp     .Lj_loop4_vec_check
.Lj_loop4_vec:
    vmovupd (%rax,%r9,8), %ymm3 // A[i*n+j]
    vmovupd (%rsi,%r9,8), %ymm4 // x[j]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %r9
.Lj_loop4_vec_check:
    cmpq    %r10, %r9
    jl      .Lj_loop4_vec

    // Scalar remainder for j
    cmpq    %rbx, %r9
    jge     .Lhorizontal_sum
.Lj_loop4_scalar:
    vmovsd  (%rax,%r9,8), %xmm3
    vmovsd  (%rsi,%r9,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lj_loop4_scalar

.Lhorizontal_sum:
    // Horizontal sum of ymm2 (4 doubles)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2 // low+high
    vhaddpd %xmm2, %xmm2, %xmm2 // pairwise add -> total sum in low lane

    // Add scalar remainder
    vaddsd  %xmm6, %xmm2, %xmm2

    // Multiply by alpha
    vmulsd  %xmm0, %xmm2, %xmm2

    // Add to w[i]
    vmovsd  (%rdi,%r8,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%r8,8)

    incq    %r8
    cmpq    %rbx, %r8
    jl      .Li_loop4

    // Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
