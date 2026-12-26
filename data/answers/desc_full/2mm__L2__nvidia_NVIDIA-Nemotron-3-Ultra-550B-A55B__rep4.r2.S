.section .text
.globl mm2
.type mm2, @function
mm2:
    // ========== PROLOGUE ==========
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load stack arguments (7th, 8th, 9th) using %rbp
    movq    16(%rbp), %r13     // B (nk x nj)
    movq    24(%rbp), %r14     // C (nj x nl)
    movq    32(%rbp), %r15     // D (ni x nl)

    // ========== REGISTER MAP ==========
    // %rdi = ni (must preserve)
    // %rsi = nj (must preserve)
    // %r12 = nk (callee-saved)
    // %r11 = nl (caller-saved, no calls so ok)
    // %r8  = tmp (ni x nj)
    // %r9  = A (ni x nk)
    // %r13 = B (nk x nj)
    // %r14 = C (nj x nl)
    // %r15 = D (ni x nl)
    // %rbx = i (outer loop)
    // %rax = j / l (column index)
    // %rcx = base pointers / stride
    // %rdx = base pointers
    // %r10 = stride_B / stride_C
    // %r8  = k (reduction index) in kernel1 (tmp not needed in inner loop)
    // %r9  = k in kernel2? No, %r9=A not used in kernel2. Use %r9 for k in kernel2.
    // %xmm0 = alpha, %xmm1 = beta

    movq    %rdx, %r12         // %r12 = nk
    movq    %rcx, %r11         // %r11 = nl

    // ========== KERNEL 1: tmp = alpha * A * B ==========
    vbroadcastsd %xmm0, %ymm0          // ymm0 = alpha broadcast

    // stride_B = nj * 8
    movq    %rsi, %r10
    salq    $3, %r10                   // %r10 = stride_B

    xorq    %rbx, %rbx                 // i = 0
.L_i1:
    cmpq    %rdi, %rbx
    jge     .L_end_i1

    // base_A_i = A + i * nk * 8
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r9,%rax,8), %rdx         // %rdx = base_A_i

    // base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %rcx         // %rcx = base_tmp_i

    xorq    %rax, %rax                 // j = 0
.L_j1_vec:
    // Vectorized: 4 columns (nj - j >= 4)
    movq    %rsi, %rdi
    subq    %rax, %rdi
    cmpq    $4, %rdi
    jl      .L_j1_scalar

    vxorpd  %ymm1, %ymm1, %ymm1        // ymm1 = accumulator
    leaq    (%r13,%rax,8), %rdi        // %rdi = ptr_B = B + j*8
    xorq    %r8, %r8                   // %r8 = k = 0 (tmp in %r8 no longer needed)
.L_k1:
    cmpq    %r12, %r8                  // k < nk?
    jge     .L_end_k1

    vbroadcastsd (%rdx,%r8,8), %ymm2   // broadcast A[i*nk + k]
    vmovupd      (%rdi), %ymm3         // load B[k][j..j+3]
    vmulpd       %ymm2, %ymm3, %ymm2
    vaddpd       %ymm2, %ymm1, %ymm1
    addq         %r10, %rdi            // ptr_B += stride_B
    incq         %r8
    jmp          .L_k1
.L_end_k1:

    vmulpd  %ymm0, %ymm1, %ymm1        // * alpha
    vmovupd %ymm1, (%rcx,%rax,8)       // store tmp[i][j..j+3]

    addq    $4, %rax
    jmp     .L_j1_vec

.L_j1_scalar:
.L_j1_scalar_loop:
    cmpq    %rsi, %rax                 // j < nj?
    jge     .L_end_j1

    leaq    (%r13,%rax,8), %rdi        // ptr_B = B + j*8
    vxorpd  %xmm1, %xmm1, %xmm1        // scalar accumulator
    xorq    %r8, %r8                   // k = 0
.L_k1_scalar:
    cmpq    %r12, %r8                  // k < nk?
    jge     .L_end_k1_scalar

    vmovsd  (%rdx,%r8,8), %xmm2        // A[i*nk + k]
    vmovsd  (%rdi), %xmm3              // B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    %r10, %rdi                 // ptr_B += stride_B
    incq    %r8
    jmp     .L_k1_scalar
.L_end_k1_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1        // * alpha
    vmovsd  %xmm1, (%rcx,%rax,8)       // store tmp[i][j]
    incq    %rax
    jmp     .L_j1_scalar_loop

.L_end_j1:
    incq    %rbx
    jmp     .L_i1

.L_end_i1:
    // ========== KERNEL 2: D = tmp * C + beta * D ==========
    vbroadcastsd %xmm1, %ymm1          // ymm1 = beta broadcast

    // stride_C = nl * 8
    movq    %r11, %r10
    salq    $3, %r10                   // %r10 = stride_C

    xorq    %rbx, %rbx                 // i = 0
.L_i2:
    cmpq    %rdi, %rbx
    jge     .L_end_i2

    // base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %rdx         // %rdx = base_tmp_i

    // base_D_i = D + i * nl * 8
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %rcx        // %rcx = base_D_i

    xorq    %rax, %rax                 // l = 0
.L_l2_vec:
    // Vectorized: 4 columns (nl - l >= 4)
    movq    %r11, %rdi
    subq    %rax, %rdi
    cmpq    $4, %rdi
    jl      .L_l2_scalar

    vxorpd  %ymm2, %ymm2, %ymm2        // accumulator
    leaq    (%r14,%rax,8), %rdi        // ptr_C = C + l*8
    xorq    %r9, %r9                   // %r9 = j = 0 (A in %r9 not used in kernel2)
.L_j2:
    cmpq    %rsi, %r9                  // j < nj?
    jge     .L_end_j2

    vbroadcastsd (%rdx,%r9,8), %ymm3   // broadcast tmp[i][j]
    vmovupd      (%rdi), %ymm4         // load C[j][l..l+3]
    vmulpd       %ymm3, %ymm4, %ymm3
    vaddpd       %ymm3, %ymm2, %ymm2
    addq         %r10, %rdi            // ptr_C += stride_C
    incq         %r9
    jmp          .L_j2
.L_end_j2:

    vmovupd (%rcx,%rax,8), %ymm3       // load D[i][l..l+3]
    vmulpd  %ymm1, %ymm3, %ymm3        // beta * D
    vaddpd  %ymm2, %ymm3, %ymm3        // + accumulator
    vmovupd %ymm3, (%rcx,%rax,8)       // store D

    addq    $4, %rax
    jmp     .L_l2_vec

.L_l2_scalar:
.L_l2_scalar_loop:
    cmpq    %r11, %rax                 // l < nl?
    jge     .L_end_l2

    vxorpd  %xmm2, %xmm2, %xmm2        // scalar accumulator
    leaq    (%r14,%rax,8), %rdi        // ptr_C = C + l*8
    xorq    %r9, %r9                   // j = 0
.L_j2_scalar:
    cmpq    %rsi, %r9                  // j < nj?
    jge     .L_end_j2_scalar

    vmovsd  (%rdx,%r9,8), %xmm3        // tmp[i][j]
    vmovsd  (%rdi), %xmm4              // C[j][l]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r10, %rdi                 // ptr_C += stride_C
    incq    %r9
    jmp     .L_j2_scalar
.L_end_j2_scalar:
    vmovsd  (%rcx,%rax,8), %xmm3       // D[i][l]
    vmulsd  %xmm1, %xmm3, %xmm3        // beta * D
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)       // store D
    incq    %rax
    jmp     .L_l2_scalar_loop

.L_end_l2:
    incq    %rbx
    jmp     .L_i2

.L_end_i2:
    // ========== EPILOGUE ==========
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
