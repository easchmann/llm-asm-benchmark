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

    // Load stack arguments (7th, 8th, 9th integer args): B, C, D
    // At entry: 8(%rsp)=return addr, 16(%rsp)=B, 24(%rsp)=C, 32(%rsp)=D
    movq    16(%rsp), %rax     // B
    movq    24(%rsp), %r10     // C
    movq    32(%rsp), %r11     // D

    // Save C, D, and nl (RCX) on stack to free registers for first kernel
    pushq   %r10               // save C
    pushq   %r11               // save D
    pushq   %rcx               // save nl

    // Registers now:
    // %rdi = ni, %rsi = nj, %rdx = nk
    // %r8  = tmp, %r9  = A, %rax = B
    // %r10, %r11, %rcx free for scratch
    // %xmm0 = alpha, %xmm1 = beta

    // ---------- First kernel: tmp = alpha * A * B ----------
    vbroadcastsd %xmm0, %ymm0          // broadcast alpha

    movq    %rsi, %r15
    salq    $3, %r15                   // %r15 = stride_B = nj * 8

    xorq    %rbx, %rbx                 // i = 0
.L_i1:
    cmpq    %rdi, %rbx
    jge     .L_end_i1

    // base_A_i = A + i * nk * 8
    movq    %rbx, %rcx
    imulq   %rdx, %rcx
    leaq    (%r9,%rcx,8), %r14         // %r14 = base_A_i

    // base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rcx
    imulq   %rsi, %rcx
    leaq    (%r8,%rcx,8), %r10         // %r10 = base_tmp_i

    xorq    %r12, %r12                 // j = 0
.L_j1_vec:
    // Vectorized loop: process 4 columns at a time
    movq    %rsi, %rcx
    subq    %r12, %rcx
    cmpq    $4, %rcx
    jl      .L_j1_scalar

    vxorpd  %ymm2, %ymm2, %ymm2        // accumulator = 0
    leaq    (%rax,%r12,8), %r11        // %r11 = ptr_B = B + j*8
    xorq    %r13, %r13                 // k = 0
.L_k1:
    cmpq    %rdx, %r13
    jge     .L_end_k1

    vbroadcastsd (%r14,%r13,8), %ymm3  // broadcast A[i*nk + k]
    vmovupd      (%r11), %ymm4         // load 4 doubles from B[k][j..j+3]
    vmulpd       %ymm3, %ymm4, %ymm3
    vaddpd       %ymm3, %ymm2, %ymm2
    addq         %r15, %r11            // ptr_B += stride_B
    incq         %r13
    jmp          .L_k1
.L_end_k1:

    vmulpd  %ymm0, %ymm2, %ymm2        // multiply by alpha
    vmovupd %ymm2, (%r10,%r12,8)       // store to tmp[i][j..j+3]

    addq    $4, %r12
    jmp     .L_j1_vec

.L_j1_scalar:
    // Scalar loop for remaining columns
.L_j1_scalar_loop:
    cmpq    %rsi, %r12
    jge     .L_end_j1

    leaq    (%rax,%r12,8), %r11        // ptr_B = B + j*8
    vxorpd  %xmm2, %xmm2, %xmm2        // scalar accumulator
    xorq    %r13, %r13                 // k = 0
.L_k1_scalar:
    cmpq    %rdx, %r13
    jge     .L_end_k1_scalar

    vmovsd  (%r14,%r13,8), %xmm3       // A[i*nk + k]
    vmovsd  (%r11), %xmm4              // B[k][j]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r15, %r11                 // ptr_B += stride_B
    incq    %r13
    jmp     .L_k1_scalar
.L_end_k1_scalar:
    vmulsd  %xmm0, %xmm2, %xmm2        // multiply by alpha
    vmovsd  %xmm2, (%r10,%r12,8)       // store to tmp[i][j]
    incq    %r12
    jmp     .L_j1_scalar_loop

.L_end_j1:
    incq    %rbx
    jmp     .L_i1

.L_end_i1:
    // Restore nl, D, C
    popq    %rcx        // nl
    popq    %r11        // D
    popq    %r10        // C

    // ---------- Second kernel: D = tmp * C + beta * D ----------
    vbroadcastsd %xmm1, %ymm1          // broadcast beta

    movq    %rcx, %r14
    salq    $3, %r14                   // %r14 = stride_C = nl * 8

    xorq    %rbx, %rbx                 // i = 0
.L_i2:
    cmpq    %rdi, %rbx
    jge     .L_end_i2

    // base_tmp_i = tmp + i * nj * 8
    movq    %rbx, %rdx
    imulq   %rsi, %rdx
    leaq    (%r8,%rdx,8), %r15         // %r15 = base_tmp_i

    // base_D_i = D + i * nl * 8
    movq    %rbx, %rdx
    imulq   %rcx, %rdx
    leaq    (%r11,%rdx,8), %rax        // %rax = base_D_i

    xorq    %r12, %r12                 // l = 0
.L_l2_vec:
    // Vectorized loop: process 4 columns at a time
    movq    %rcx, %rdx
    subq    %r12, %rdx
    cmpq    $4, %rdx
    jl      .L_l2_scalar

    vxorpd  %ymm2, %ymm2, %ymm2        // accumulator = 0
    leaq    (%r10,%r12,8), %rdx        // %rdx = ptr_C = C + l*8
    xorq    %r13, %r13                 // j = 0
.L_j2:
    cmpq    %rsi, %r13
    jge     .L_end_j2

    vbroadcastsd (%r15,%r13,8), %ymm3  // broadcast tmp[i][j]
    vmovupd      (%rdx), %ymm4         // load 4 doubles from C[j][l..l+3]
    vmulpd       %ymm3, %ymm4, %ymm3
    vaddpd       %ymm3, %ymm2, %ymm2
    addq         %r14, %rdx            // ptr_C += stride_C
    incq         %r13
    jmp          .L_j2
.L_end_j2:

    vmovupd (%rax,%r12,8), %ymm3       // load D[i][l..l+3]
    vmulpd  %ymm1, %ymm3, %ymm3        // beta * D
    vaddpd  %ymm2, %ymm3, %ymm3        // + accumulator
    vmovupd %ymm3, (%rax,%r12,8)       // store to D

    addq    $4, %r12
    jmp     .L_l2_vec

.L_l2_scalar:
    // Scalar loop for remaining columns
.L_l2_scalar_loop:
    cmpq    %rcx, %r12
    jge     .L_end_l2

    vxorpd  %xmm2, %xmm2, %xmm2        // scalar accumulator
    leaq    (%r10,%r12,8), %rdx        // ptr_C = C + l*8
    xorq    %r13, %r13                 // j = 0
.L_j2_scalar:
    cmpq    %rsi, %r13
    jge     .L_end_j2_scalar

    vmovsd  (%r15,%r13,8), %xmm3       // tmp[i][j]
    vmovsd  (%rdx), %xmm4              // C[j][l]
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %r14, %rdx                 // ptr_C += stride_C
    incq    %r13
    jmp     .L_j2_scalar
.L_end_j2_scalar:
    vmovsd  (%rax,%r12,8), %xmm3       // D[i][l]
    vmulsd  %xmm1, %xmm3, %xmm3        // beta * D
    vaddsd  %xmm2, %xmm3, %xmm3        // + accumulator
    vmovsd  %xmm3, (%rax,%r12,8)       // store to D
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
