    .text
    .globl mm2
    .type mm2, @function

/*
    void mm2(
        long ni,        // rdi
        long nj,        // rsi
        long nk,        // rdx
        long nl,        // rcx
        double alpha,   // xmm0
        double beta,    // xmm1
        double *tmp,    // r8
        const double *A,// r9
        const double *B,// stack+8
        const double *C,// stack+16
        double *D       // stack+24
    )
*/

mm2:
    // prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               // align stack

    // load arguments from stack
    movq    16(%rbp), %r10          // B
    movq    24(%rbp), %r11          // C
    movq    32(%rbp), %rbx          // D

    // scalar broadcast of alpha and beta
    vbroadcastsd %xmm0, %ymm0       // alpha in all lanes
    vbroadcastsd %xmm1, %ymm1       // beta in all lanes

    // ========== Phase 1: tmp = alpha * A * B ==========
    movq    %rdi, %r12              // ni
    xorl    %r13d, %r13d            // i = 0

.L1_outer_i:
    cmpq    %r12, %r13
    jge     .L1_done_i
    xorl    %r14d, %r14d            // j = 0

.L1_inner_j:
    cmpq    %rsi, %r14
    jge     .L1_next_i

    // tmp[i*nj + j] = 0
    movq    %r13, %rax
    imulq   %rsi, %rax
    addq    %r14, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovapd %ymm2, (%r8,%rax,8)

    // accumulate over k
    xorl    %r15d, %r15d            // k = 0
.L1_k_loop:
    cmpq    %rdx, %r15
    jge     .L1_done_k

    // A[i*nk + k]
    movq    %r13, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax
    vmovsd  (%r9,%rax,8), %xmm2    // scalar load
    // B[k*nj + j]
    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %r14, %rax
    vmovsd  (%r10,%rax,8), %xmm3

    // tmp += alpha * A * B
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r8,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r14,8)

    incq    %r15
    jmp     .L1_k_loop

.L1_done_k:
    incq    %r14
    jmp     .L1_inner_j

.L1_next_i:
    incq    %r13
    jmp     .L1_outer_i

.L1_done_i:

    // ========== Phase 2: D = beta*D + tmp * C ==========
    xorl    %r13d, %r13d            // i = 0

.L2_outer_i:
    cmpq    %rdi, %r13
    jge     .L2_done_i
    xorl    %r14d, %r14d            // j = 0

.L2_inner_j:
    cmpq    %rcx, %r14
    jge     .L2_next_i

    // D[i*nl+j] *= beta
    movq    %r13, %rax
    imulq   %rcx, %rax
    addq    %r14, %rax
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rax,8)

    // accumulate tmp*C
    xorl    %r15d, %r15d            // k = 0
.L2_k_loop:
    cmpq    %rsi, %r15
    jge     .L2_done_k

    // tmp[i*nj + k]
    movq    %r13, %rax
    imulq   %rsi, %rax
    addq    %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm2
    // C[k*nl + j]
    movq    %r15, %rax
    imulq   %rcx, %rax
    addq    %r14, %rax
    vmovsd  (%r11,%rax,8), %xmm3

    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rbx,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r14,8)

    incq    %r15
    jmp     .L2_k_loop

.L2_done_k:
    incq    %r14
    jmp     .L2_inner_j

.L2_next_i:
    incq    %r13
    jmp     .L2_outer_i

.L2_done_i:

    // epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
