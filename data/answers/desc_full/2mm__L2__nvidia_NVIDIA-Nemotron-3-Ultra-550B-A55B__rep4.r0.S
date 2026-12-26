.section .text
.globl mm2
.type mm2, @function
mm2:
    // Prologue: save frame pointer and callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    // Save nl (4th integer argument) on the stack because we need %rcx as scratch in first kernel
    pushq   %rcx

    // Load stack arguments (7th, 8th, 9th integer args): B, C, D
    // Stack layout relative to %rbp:
    //   8(%rbp)  = return address
    //  16(%rbp)  = B
    //  24(%rbp)  = C
    //  32(%rbp)  = D
    movq    16(%rbp), %rax     // B
    movq    24(%rbp), %r10     // C
    movq    32(%rbp), %r11     // D

    // Register assignment after loading:
    // %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl (saved on stack, will restore later)
    // %r8  = tmp, %r9  = A, %rax = B, %r10 = C, %r11 = D
    // %xmm0 = alpha, %xmm1 = beta

    // ---------- First kernel: tmp = alpha * A * B ----------
    // Precompute stride_B = nj * 8
    movq    %rsi, %r15
    salq    $3, %r15               // %r15 = stride_B

    // Broadcast alpha to %ymm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rbx, %rbx             // i = 0
.L_i1:
    cmpq    %rdi, %rbx
    jge     .L_end_i1

    // base_A_i = A + i * nk * 8
    movq    %rbx, %rcx
    imulq   %rdx, %rcx
    leaq    (%r9,%rcx,8), %r14     // %r14 = base_A_i

    xorq    %r12, %r12             // j = 0
.L_j1_vec:
    // Check if at least 4 columns remain
    movq    %rsi, %rcx
    subq    %r12, %rcx
    cmpq    $4, %rcx
    jl      .L_j1_scalar

    // Vectorized inner loop over k
    vxorpd  %ymm2, %ymm2, %ymm2    // accumulator = 0
    // ptr_B = B + j*8
    leaq    (%rax,%r12,8), %r11    // %r11 = ptr_B
    xorq    %r13, %r13             // k = 0
.L_k1:
    cmpq    %rdx, %r13
    jge     .L_end_k1

    vbroadcastsd (%r14,%r13,8), %ymm3   // broadcast A[i*nk + k]
    vmovupd      (%r11), %ymm4          // load 4 doubles from B
    vmulpd       %ymm3, %ymm4, %ymm3    // ymm3 = ymm3 * ymm4
    vaddpd       %ymm3, %ymm2, %ymm2    // accumulator += ymm3
    addq         %r15, %r11             // ptr_B += stride_B
    incq         %r13
    jmp          .L_k1
.L_end_k1:

    // Multiply accumulator by alpha
    vmulpd  %ymm0, %ymm2, %ymm2

    // Store to tmp: base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rcx
    imulq   %rsi, %rcx
    leaq    (%r8,%rcx,8), %rcx
    vmovupd %ymm2, (%rcx,%r12,8)

    addq    $4, %r12
    jmp     .L_j1_vec

.L_j1_scalar:
    // Compute base_tmp_i once for scalar loop
    movq    %rbx, %rcx
    imulq   %rsi, %rcx
    leaq    (%r8,%rcx,8), %rcx       // %rcx = base_tmp_i

.L_j1_scalar_loop:
    cmpq    %rsi, %r12
    jge     .L_end_j1

    // ptr_B = B + j*8
    leaq    (%rax,%r12,8), %r11
    vxorpd  %xmm2, %xmm2, %xmm2      // scalar accumulator
    xorq    %r13, %r13               // k = 0
.L_k1_scalar:
    cmpq    %rdx, %r13
    jge     .L_end_k1_scalar

    vmovsd  (%r14,%r13,8), %xmm3     // A[i*nk + k]
    vmovsd  (%r11), %xmm4            // B[k*nj + j]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r15, %r11               // ptr_B += stride_B
    incq    %r13
    jmp     .L_k1_scalar
.L_end_k1_scalar:
    vmulsd  %xmm0, %xmm2, %xmm2      // multiply by alpha
    vmovsd  %xmm2, (%rcx,%r12,8)     // store to tmp
    incq    %r12
    jmp     .L_j1_scalar_loop

.L_end_j1:
    incq    %rbx
    jmp     .L_i1

.L_end_i1:
    // Restore nl from stack
    popq    %rcx

    // ---------- Second kernel: D = tmp * C + beta * D ----------
    // Broadcast beta to %ymm1
    vbroadcastsd %xmm1, %ymm1

    // Precompute stride_C = nl * 8
    movq    %rcx, %r14
    salq    $3, %r14                 // %r14 = stride_C

    xorq    %rbx, %rbx               // i = 0
.L_i2:
    cmpq    %rdi, %rbx
    jge     .L_end_i2

    // base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rdx
    imulq   %rsi, %rdx
    leaq    (%r8,%rdx,8), %r15       // %r15 = base_tmp_i

    // base_D_i = D + i * nl * 8
    movq    %rbx, %rdx
    imulq   %rcx, %rdx
    leaq    (%r11,%rdx,8), %rax      // %rax = base_D_i

    xorq    %r12, %r12               // l = 0
.L_l2_vec:
    // Check if at least 4 columns remain
    movq    %rcx, %rdx
    subq    %r12, %rdx
    cmpq    $4, %rdx
    jl      .L_l2_scalar

    vxorpd  %ymm2, %ymm2, %ymm2      // accumulator = 0
    // ptr_C = C + l*8
    leaq    (%r10,%r12,8), %rdx      // %rdx = ptr_C
    xorq    %r13, %r13               // j = 0
.L_j2:
    cmpq    %rsi, %r13
    jge     .L_end_j2

    vbroadcastsd (%r15,%r13,8), %ymm3   // broadcast tmp[i*nj + j]
    vmovupd      (%rdx), %ymm4          // load 4 doubles from C
    vmulpd       %ymm3, %ymm4, %ymm3    // ymm3 = ymm3 * ymm4
    vaddpd       %ymm3, %ymm2, %ymm2    // accumulator += ymm3
    addq         %r14, %rdx             // ptr_C += stride_C
    incq         %r13
    jmp          .L_j2
.L_end_j2:

    // Load D vector, multiply by beta, add accumulator, store
    vmovupd (%rax,%r12,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%r12,8)

    addq    $4, %r12
    jmp     .L_l2_vec

.L_l2_scalar:
.L_l2_scalar_loop:
    cmpq    %rcx, %r12
    jge     .L_end_l2

    vxorpd  %xmm2, %xmm2, %xmm2      // scalar accumulator
    // ptr_C = C + l*8
    leaq    (%r10,%r12,8), %rdx
    xorq    %r13, %r13               // j = 0
.L_j2_scalar:
    cmpq    %rsi, %r13
    jge     .L_end_j2_scalar

    vmovsd  (%r15,%r13,8), %xmm3     // tmp[i*nj + j]
    vmovsd  (%rdx), %xmm4            // C[j*nl + l]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r14, %rdx               // ptr_C += stride_C
    incq    %r13
    jmp     .L_j2_scalar
.L_end_j2_scalar:
    // Load D[i*nl + l], multiply by beta, add accumulator, store
    vmovsd  (%rax,%r12,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax,%r12,8)
    incq    %r12
    jmp     .L_l2_scalar_loop

.L_end_l2:
    incq    %rbx
    jmp     .L_i2

.L_end_i2:
    // Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
