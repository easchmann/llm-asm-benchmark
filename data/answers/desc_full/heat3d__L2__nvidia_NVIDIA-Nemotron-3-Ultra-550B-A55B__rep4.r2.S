.section .rodata
.align 32
CONST_6:
    .double 6.0
CONST_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function

.macro UPDATE src dst
    // i_cnt = n-2
    movq    %rbx, %r8
    subq    $2, %r8

    // vec_cnt = i_cnt / 4, rem_cnt = i_cnt % 4
    movq    %r8, %r10
    shrq    $2, %r10
    movq    %r10, 56(%rsp)        // store vec_cnt
    movq    %r8, %rax
    andq    $3, %rax
    movq    %rax, 48(%rsp)        // store rem_cnt

    // Initialize row_start pointers (for i=1, j=1, k=1) on stack
    // ROW_CURR = src + stride_i + stride_j + 8
    leaq    8(\src, %r12, 1), %rax
    addq    %rbp, %rax
    movq    %rax, 0(%rsp)
    // ROW_IM1 = src + stride_j + 8
    leaq    8(\src, %rbp, 1), %rax
    movq    %rax, 8(%rsp)
    // ROW_IP1 = src + 2*stride_i + stride_j + 8
    leaq    8(\src, %r12, 2), %rax
    addq    %rbp, %rax
    movq    %rax, 16(%rsp)
    // ROW_JM1 = src + stride_i + 8
    leaq    8(\src, %r12, 1), %rax
    movq    %rax, 24(%rsp)
    // ROW_JP1 = src + stride_i + 2*stride_j + 8
    leaq    8(\src, %r12, 1), %rax
    addq    %rbp, %rax
    addq    %rbp, %rax
    movq    %rax, 32(%rsp)
    // ROW_DST = dst + stride_i + stride_j + 8
    leaq    8(\dst, %r12, 1), %rax
    addq    %rbp, %rax
    movq    %rax, 40(%rsp)

.L_i_loop_\@:
    movq    %r8, %r9           // j_cnt = i_cnt

.L_j_loop_\@:
    // Load row_start pointers into current pointers
    movq    0(%rsp), %rax      // ptr_curr
    movq    8(%rsp), %rcx      // ptr_im1
    movq    16(%rsp), %rdx     // ptr_ip1
    movq    24(%rsp), %rsi     // ptr_jm1
    movq    32(%rsp), %rdi     // ptr_jp1
    movq    40(%rsp), %r11     // ptr_dst

    // Reset vec_cnt for this j
    movq    56(%rsp), %r10

    // Vector loop
    testq   %r10, %r10
    jz      .L_scalar_loop_\@

.L_vec_loop_\@:
    vmovupd (%rax), %ymm0           // center
    vmovupd -8(%rax), %ymm1         // center_m1 (k-1)
    vmovupd 8(%rax), %ymm2          // center_p1 (k+1)
    vmovupd (%rcx), %ymm3           // im1
    vmovupd (%rdx), %ymm4           // ip1
    vmovupd (%rsi), %ymm5           // jm1
    vmovupd (%rdi), %ymm6           // jp1

    vaddpd  %ymm3, %ymm4, %ymm7     // im1 + ip1
    vaddpd  %ymm5, %ymm7, %ymm7     // + jm1
    vaddpd  %ymm6, %ymm7, %ymm7     // + jp1
    vaddpd  %ymm1, %ymm7, %ymm7     // + center_m1
    vaddpd  %ymm2, %ymm7, %ymm7     // + center_p1

    vmulpd  %ymm8, %ymm0, %ymm10    // 6 * center
    vsubpd  %ymm10, %ymm7, %ymm7    // sum - 6*center
    vmulpd  %ymm9, %ymm7, %ymm7     // * 0.125
    vaddpd  %ymm0, %ymm7, %ymm7     // + center

    vmovupd %ymm7, (%r11)           // store result

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r11

    decq    %r10
    jnz     .L_vec_loop_\@

.L_scalar_loop_\@:
    movq    48(%rsp), %r10          // rem_cnt
    testq   %r10, %r10
    jz      .L_j_loop_end_\@

.L_scalar_body_\@:
    vmovsd  (%rax), %xmm0           // center
    vmovsd  -8(%rax), %xmm1         // center_m1
    vmovsd  8(%rax), %xmm2          // center_p1
    vmovsd  (%rcx), %xmm3           // im1
    vmovsd  (%rdx), %xmm4           // ip1
    vmovsd  (%rsi), %xmm5           // jm1
    vmovsd  (%rdi), %xmm6           // jp1

    vaddsd  %xmm3, %xmm4, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7

    vmulsd  %xmm8, %xmm0, %xmm10    // 6 * center
    vsubsd  %xmm10, %xmm7, %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7     // * 0.125
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%r11)

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r11

    decq    %r10
    jnz     .L_scalar_body_\@

.L_j_loop_end_\@:
    // Advance row_start pointers by stride_j for next j
    addq    %rbp, 0(%rsp)
    addq    %rbp, 8(%rsp)
    addq    %rbp, 16(%rsp)
    addq    %rbp, 24(%rsp)
    addq    %rbp, 32(%rsp)
    addq    %rbp, 40(%rsp)

    decq    %r9
    jnz     .L_j_loop_\@

    // After j-loop, row_start pointers are at j=n-1. Subtract j_stride_total to return to j=1.
    movq    64(%rsp), %rax          // j_stride_total
    subq    %rax, 0(%rsp)
    subq    %rax, 8(%rsp)
    subq    %rax, 16(%rsp)
    subq    %rax, 24(%rsp)
    subq    %rax, 32(%rsp)
    subq    %rax, 40(%rsp)

    // Advance row_start pointers by stride_i for next i
    addq    %r12, 0(%rsp)
    addq    %r12, 8(%rsp)
    addq    %r12, 16(%rsp)
    addq    %r12, 24(%rsp)
    addq    %r12, 32(%rsp)
    addq    %r12, 40(%rsp)

    decq    %r8
    jnz     .L_i_loop_\@
.endm

heat3d:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Allocate stack space: 6 row_start pointers (48) + rem_cnt (8) + vec_cnt (8) + j_stride_total (8) = 72, align to 80
    subq    $80, %rsp

    // Save arguments
    movq    %rsi, %rbx        // n
    movq    %rdi, %r13        // tsteps
    movq    %rdx, %r14        // A
    movq    %rcx, %r15        // B

    // Compute strides in bytes
    movq    %rbx, %rbp        // stride_j = n
    salq    $3, %rbp          // stride_j *= 8
    movq    %rbx, %r12
    imulq   %rbp, %r12        // stride_i = n * stride_j = n*n*8

    // Precompute j_stride_total = (n-2) * stride_j
    movq    %rbx, %rax
    subq    $2, %rax          // n-2
    imulq   %rbp, %rax        // (n-2)*stride_j
    movq    %rax, 64(%rsp)    // store at fixed offset

    // Load constants into YMM and XMM registers
    vbroadcastsd CONST_6(%rip), %ymm8
    vbroadcastsd CONST_0_125(%rip), %ymm9
    vmovsd       CONST_6(%rip), %xmm8
    vmovsd       CONST_0_125(%rip), %xmm9

.L_tsteps_loop:
    // Step 1: A -> B
    UPDATE  %r14, %r15
    // Step 2: B -> A
    UPDATE  %r15, %r14

    decq    %r13
    jnz     .L_tsteps_loop

    // Epilogue
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
