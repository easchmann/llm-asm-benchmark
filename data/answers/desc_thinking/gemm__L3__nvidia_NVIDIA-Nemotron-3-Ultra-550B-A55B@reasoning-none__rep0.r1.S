.text
.globl gemm
.type gemm, @function
.align 32

gemm:
    /*
     * System V AMD64 ABI calling convention:
     * RDI  = ni (long)
     * RSI  = nj (long)
     * RDX  = nk (long)
     * XMM0 = alpha (double)
     * XMM1 = beta (double)
     * R8   = *C (double*)
     * R9   = *A (double*)
     * [RSP+8] = *B (double*)  (after pushing 6 regs: 48(%rsp))
     */

    /* Prologue: Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %r8,  %r15        /* C */
    movq    %r9,  %rbx        /* A */

    /* Load B pointer from stack (48 bytes offset after 6 pushes) */
    movq    48(%rsp), %rdi    /* B */

    /* Broadcast alpha and beta to YMM registers (4 doubles each) */
    vmovsd  %xmm0, -8(%rsp)   /* spill alpha */
    vmovsd  %xmm1, -16(%rsp)  /* spill beta */
    vbroadcastsd -8(%rsp), %ymm4   /* ymm4 = alpha */
    vbroadcastsd -16(%rsp), %ymm5  /* ymm5 = beta */

    /* Main loop over i (rows of A and C), process 4 rows at a time */
    xorq    %rax, %rax        /* i = 0 */

.outer_loop_i:
    cmpq    %r12, %rax
    jge     .end_outer_i

    /* Check if at least 4 rows remain */
    leaq    4(%rax), %r8
    cmpq    %r12, %r8
    jg      .process_remainder_rows

    /* Process 4 rows: i, i+1, i+2, i+3 */
    /* Compute base pointers for 4 rows of C: C + (i + row)*nj */
    movq    %rax, %r8
    imulq   %r13, %r8               /* i * nj */
    leaq    (%r15,%r8,8), %r8       /* C row i */
    leaq    (%r8,%r13,8), %r9       /* C row i+1 */
    leaq    (%r9,%r13,8), %r10      /* C row i+2 */
    leaq    (%r10,%r13,8), %r11     /* C row i+3 */

    /* Initialize 16 accumulators (4 rows x 4 columns per YMM) to zero */
    vxorpd  %ymm6,  %ymm6,  %ymm6
    vxorpd  %ymm7,  %ymm7,  %ymm7
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %ymm12, %ymm12, %ymm12
    vxorpd  %ymm13, %ymm13, %ymm13
    vxorpd  %ymm14, %ymm14, %ymm14
    vxorpd  %ymm15, %ymm15, %ymm15
    vxorpd  %ymm0,  %ymm0,  %ymm0
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm16, %ymm16, %ymm16
    vxorpd  %ymm17, %ymm17, %ymm17

    /* Loop over k (columns of A / rows of B) */
    xorq    %rcx, %rcx        /* k = 0 */

.loop_k:
    cmpq    %r14, %rcx
    jge     .end_k

    /* Load A elements for 4 rows at column k: A[row*nk + k] */
    /* Row i */
    movq    %rax, %rdx
    imulq   %r14, %rdx            /* i * nk */
    addq    %rcx, %rdx            /* i*nk + k */
    vmovsd  (%rbx,%rdx,8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    /* Row i+1 */
    leaq    1(%rax), %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rbx,%rdx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    /* Row i+2 */
    leaq    2(%rax), %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rbx,%rdx,8), %xmm8
    vbroadcastsd %xmm8, %ymm8

    /* Row i+3 */
    leaq    3(%rax), %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rbx,%rdx,8), %xmm9
    vbroadcastsd %xmm9, %ymm9

    /* Loop over j (columns of B and C) in chunks of 4 */
    xorq    %rdi, %rdi            /* j = 0 */
    movq    %rcx, %rdx
    imulq   %r13, %rdx            /* k * nj */

.loop_j:
    cmpq    %r13, %rdi
    jge     .end_j

    /* Check if at least 4 columns remain */
    leaq    4(%rdi), %rsi
    cmpq    %r13, %rsi
    jg      .loop_j_remainder

    /* Load B[k, j:j+3] (4 doubles) */
    vmovupd (%rdi,%rdx,8), %ymm10

    /* Multiply-add: accum += A_row * B_cols */
    vfmadd231pd %ymm10, %ymm6,  %ymm0   /* row i,   cols j:j+3 */
    vfmadd231pd %ymm10, %ymm7,  %ymm1   /* row i+1, cols j:j+3 */
    vfmadd231pd %ymm10, %ymm8,  %ymm2   /* row i+2, cols j:j+3 */
    vfmadd231pd %ymm10, %ymm9,  %ymm3   /* row i+3, cols j:j+3 */

    /* Next 4 columns for row i */
    vfmadd231pd %ymm10, %ymm6,  %ymm4
    vfmadd231pd %ymm10, %ymm7,  %ymm5
    vfmadd231pd %ymm10, %ymm8,  %ymm6
    vfmadd231pd %ymm10, %ymm9,  %ymm7

    addq    $4, %rdi
    jmp     .loop_j

.loop_j_remainder:
    /* Handle remaining 1, 2, 3 columns with scalar code */
    subq    %rdi, %r13        /* r13 = remaining columns */
    /* Save nj temporarily */
    movq    %r13, %rsi
    movq    %rdi, %r13        /* r13 = j (start of remainder) */

.remainder_j_loop:
    cmpq    %rsi, %r13
    jge     .end_remainder_j

    /* Load B[k, j] */
    vmovsd  (%rdi,%rdx,8), %xmm10
    vbroadcastsd %xmm10, %ymm10

    vfmadd231pd %ymm10, %ymm6,  %ymm0
    vfmadd231pd %ymm10, %ymm7,  %ymm1
    vfmadd231pd %ymm10, %ymm8,  %ymm2
    vfmadd231pd %ymm10, %ymm9,  %ymm3

    addq    $1, %rdi
    addq    $1, %r13
    jmp     .remainder_j_loop

.end_remainder_j:
    /* Restore nj */
    movq    %rsi, %r13
    incq    %rcx
    jmp     .loop_k

.end_k:
    /* Apply beta*C + alpha*accum and store to C */
    /* Row i */
    vmovupd (%r8), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10   /* beta * C */
    vmulpd  %ymm4, %ymm0, %ymm0     /* alpha * accum */
    vaddpd  %ymm0, %ymm10, %ymm0
    vmovupd %ymm0, (%r8)

    /* Row i+1 */
    vmovupd (%r9), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm10, %ymm1
    vmovupd %ymm1, (%r9)

    /* Row i+2 */
    vmovupd (%r10), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm10, %ymm2
    vmovupd %ymm2, (%r10)

    /* Row i+3 */
    vmovupd (%r11), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm10, %ymm3
    vmovupd %ymm3, (%r11)

    addq    $4, %rax
    jmp     .outer_loop_i

.process_remainder_rows:
    /* Handle 1, 2, or 3 remaining rows */
    subq    %rax, %r12        /* r12 = remaining rows (1,2,3) */
    movq    %r12, %rsi        /* save count */
    movq    %rax, %r12        /* r12 = i (start of remainder) */

.remainder_i_loop:
    cmpq    %rsi, %r12
    jge     .end_outer_i

    /* Compute C row pointer: C + i*nj */
    movq    %r12, %r8
    imulq   %r13, %r8
    leaq    (%r15,%r8,8), %r8

    /* Initialize 4 accumulators for this row */
    vxorpd  %ymm0,  %ymm0,  %ymm0
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3

    /* Loop over k */
    xorq    %rcx, %rcx
.rem_k_loop:
    cmpq    %r14, %rcx
    jge     .rem_end_k

    /* Load A[i, k] */
    movq    %r12, %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    vmovsd  (%rbx,%rdx,8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    /* Loop over j in chunks of 4 */
    xorq    %rdi, %rdi
    movq    %rcx, %rdx
    imulq   %r13, %rdx
.rem_j_loop:
    cmpq    %r13, %rdi
    jge     .rem_end_j

    leaq    4(%rdi), %rsi
    cmpq    %r13, %rsi
    jg      .rem_j_remainder

    vmovupd (%rdi,%rdx,8), %ymm10
    vfmadd231pd %ymm10, %ymm6, %ymm0
    vfmadd231pd %ymm10, %ymm6, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm10, %ymm6, %ymm3

    addq    $4, %rdi
    jmp     .rem_j_loop

.rem_j_remainder:
    subq    %rdi, %r13
    movq    %r13, %rsi
    movq    %rdi, %r13
.rem_scalar_j:
    cmpq    %rsi, %r13
    jge     .rem_end_j_scalar

    vmovsd  (%rdi,%rdx,8), %xmm10
    vbroadcastsd %xmm10, %ymm10
    vfmadd231pd %ymm10, %ymm6, %ymm0

    addq    $1, %rdi
    addq    $1, %r13
    jmp     .rem_scalar_j

.rem_end_j_scalar:
    movq    %rsi, %r13
.rem_end_j:
    incq    %rcx
    jmp     .rem_k_loop

.rem_end_k:
    /* Store result for this row */
    vmovupd (%r8), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm0
    vmovupd %ymm0, (%r8)

    addq    $1, %r12
    jmp     .remainder_i_loop

.end_outer_i:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
