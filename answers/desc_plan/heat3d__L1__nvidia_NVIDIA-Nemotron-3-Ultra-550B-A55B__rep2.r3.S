/*
 * heat3d - 3D heat equation solver with AVX2 vectorization
 * System V AMD64 ABI, GNU Assembler (AT&T syntax)
 */

.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ---------- Prologue ---------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Argument setup ---------- */
    /* RDI = tsteps, RSI = n, RDX = A, RCX = B */
    movq    %rdi, %rbx            /* RBX = tsteps (callee-saved) */
    movq    %rsi, %r12            /* R12 = n (will save to stack) */
    movq    %rdx, %r13            /* R13 = src_global (A) */
    movq    %rcx, %r14            /* R14 = dst_global (B) */

    /* Save n to stack slot -8(%rsp) */
    movq    %r12, -8(%rsp)

    /* Compute strides: stride_j = n*8, stride_i = n*n*8 */
    movq    %r12, %rax
    shlq    $3, %rax              /* rax = n*8 */
    movq    %rax, %r15            /* R15 = stride_j */
    imulq   %r12, %rax            /* rax = n*n*8 */
    movq    %rax, %rbp            /* RBP = stride_i */

    /* Load constants */
    vmovupd c_0_125(%rip), %ymm0  /* ymm0 = 0.125 x4 */
    vmovupd c_0_25(%rip),  %ymm1  /* ymm1 = 0.25  x4 */

    /* ---------- Outer time-step loop ---------- */
.L_tstep_loop:
/* ---------- STEP 1: src=R13, dst=R14 ---------- */
    movq    $1, %rsi
.L_i_loop_1:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rsi
    jge     .L_i_loop_end_1

    movq    %rsi, %rax
    imulq   %rbp, %rax

    movq    %r13, %r8
    addq    %rax, %r8
    movq    %r8, %r9
    addq    %rbp, %r9
    movq    %r8, %r10
    subq    %rbp, %r10
    movq    %r14, %r12
    addq    %rax, %r12

    movq    %r8,  -40(%rsp)
    movq    %r9,  -32(%rsp)
    movq    %r10, -24(%rsp)
    movq    %r12, -16(%rsp)

    movq    $1, %rdi
.L_j_loop_1:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rdi
    jge     .L_j_loop_end_1

    movq    -40(%rsp), %r8
    movq    -32(%rsp), %r9
    movq    -24(%rsp), %r10
    movq    -16(%rsp), %r12

    movq    %rdi, %rcx
    imulq   %r15, %rcx

    movq    %r8, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    movq    %r8, %rdx
    addq    %rcx, %rdx
    subq    %r15, %rdx
    addq    %rcx, %r8
    addq    %rcx, %r9
    addq    %rcx, %r10
    addq    %rcx, %r12

    /* k-loop: process 4 elements per vector iteration */
    movq    -8(%rsp), %rax
    subq    $2, %rax            /* rax = n-2 */
    movq    $8, %rcx            /* rcx = starting byte offset for k=1 */
    shrq    $2, %rax            /* rax = (n-2)/4 = vector iteration count */
    testq   %rax, %rax
    jz      .L_k_remainder_1

.L_k_vec_loop_1:
    vmovupd (%r8, %rcx),    %ymm2   /* center */
    vmovupd 8(%r8, %rcx),   %ymm3   /* k+1 */
    vmovupd -8(%r8, %rcx),  %ymm4   /* k-1 */
    vmovupd (%r9, %rcx),    %ymm5   /* i+1 */
    vmovupd (%r10, %rcx),   %ymm6   /* i-1 */
    vmovupd (%r11, %rcx),   %ymm7   /* j+1 */
    vmovupd (%rdx, %rcx),   %ymm8   /* j-1 */

    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9    /* ymm9 = sum of 6 neighbors */
    vmulpd  %ymm0, %ymm9, %ymm9     /* 0.125 * sum_neighbors */
    vmulpd  %ymm1, %ymm2, %ymm10    /* 0.25 * center */
    vaddpd  %ymm9, %ymm10, %ymm9    /* result */
    vmovupd %ymm9, (%r12, %rcx)     /* store */

    addq    $32, %rcx
    decq    %rax
    jnz     .L_k_vec_loop_1

.L_k_remainder_1:
    movq    -8(%rsp), %rax
    subq    $2, %rax
    andq    $3, %rax              /* rax = (n-2)%4 */
    testq   %rax, %rax
    jz      .L_j_next_1

    /* %rcx holds current k-offset, %rax = remainder count (1..3) */
.L_rem_loop_1:
    vmovsd  (%r8, %rcx),    %xmm2
    vmovsd  8(%r8, %rcx),   %xmm3
    vmovsd  -8(%r8, %rcx),  %xmm4
    vmovsd  (%r9, %rcx),    %xmm5
    vmovsd  (%r10, %rcx),   %xmm6
    vmovsd  (%r11, %rcx),   %xmm7
    vmovsd  (%rdx, %rcx),   %xmm8

    vaddsd  %xmm3, %xmm4, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vaddsd  %xmm7, %xmm8, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm2, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm9, (%r12, %rcx)

    addq    $8, %rcx
    decq    %rax
    jnz     .L_rem_loop_1

.L_j_next_1:
    incq    %rdi
    jmp     .L_j_loop_1

.L_j_loop_end_1:
    incq    %rsi
    jmp     .L_i_loop_1

.L_i_loop_end_1:
/* Swap src/dst */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

/* ---------- STEP 2: src=R13, dst=R14 (swapped) ---------- */
    movq    $1, %rsi
.L_i_loop_2:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rsi
    jge     .L_i_loop_end_2

    movq    %rsi, %rax
    imulq   %rbp, %rax

    movq    %r13, %r8
    addq    %rax, %r8
    movq    %r8, %r9
    addq    %rbp, %r9
    movq    %r8, %r10
    subq    %rbp, %r10
    movq    %r14, %r12
    addq    %rax, %r12

    movq    %r8,  -40(%rsp)
    movq    %r9,  -32(%rsp)
    movq    %r10, -24(%rsp)
    movq    %r12, -16(%rsp)

    movq    $1, %rdi
.L_j_loop_2:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rdi
    jge     .L_j_loop_end_2

    movq    -40(%rsp), %r8
    movq    -32(%rsp), %r9
    movq    -24(%rsp), %r10
    movq    -16(%rsp), %r12

    movq    %rdi, %rcx
    imulq   %r15, %rcx

    movq    %r8, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    movq    %r8, %rdx
    addq    %rcx, %rdx
    subq    %r15, %rdx
    addq    %rcx, %r8
    addq    %rcx, %r9
    addq    %rcx, %r10
    addq    %rcx, %r12

    /* k-loop: process 4 elements per vector iteration */
    movq    -8(%rsp), %rax
    subq    $2, %rax            /* rax = n-2 */
    movq    $8, %rcx            /* rcx = starting byte offset for k=1 */
    shrq    $2, %rax            /* rax = (n-2)/4 = vector iteration count */
    testq   %rax, %rax
    jz      .L_k_remainder_2

.L_k_vec_loop_2:
    vmovupd (%r8, %rcx),    %ymm2
    vmovupd 8(%r8, %rcx),   %ymm3
    vmovupd -8(%r8, %rcx),  %ymm4
    vmovupd (%r9, %rcx),    %ymm5
    vmovupd (%r10, %rcx),   %ymm6
    vmovupd (%r11, %rcx),   %ymm7
    vmovupd (%rdx, %rcx),   %ymm8

    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9
    vmulpd  %ymm0, %ymm9, %ymm9
    vmulpd  %ymm1, %ymm2, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    vmovupd %ymm9, (%r12, %rcx)

    addq    $32, %rcx
    decq    %rax
    jnz     .L_k_vec_loop_2

.L_k_remainder_2:
    movq    -8(%rsp), %rax
    subq    $2, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_j_next_2

    /* %rcx holds current k-offset, %rax = remainder count (1..3) */
.L_rem_loop_2:
    vmovsd  (%r8, %rcx),    %xmm2
    vmovsd  8(%r8, %rcx),   %xmm3
    vmovsd  -8(%r8, %rcx),  %xmm4
    vmovsd  (%r9, %rcx),    %xmm5
    vmovsd  (%r10, %rcx),   %xmm6
    vmovsd  (%r11, %rcx),   %xmm7
    vmovsd  (%rdx, %rcx),   %xmm8

    vaddsd  %xmm3, %xmm4, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vaddsd  %xmm7, %xmm8, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm2, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm9, (%r12, %rcx)

    addq    $8, %rcx
    decq    %rax
    jnz     .L_rem_loop_2

.L_j_next_2:
    incq    %rdi
    jmp     .L_j_loop_2

.L_j_loop_end_2:
    incq    %rsi
    jmp     .L_i_loop_2

.L_i_loop_end_2:
/* Swap back */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    decq    %rbx
    jnz     .L_tstep_loop

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
