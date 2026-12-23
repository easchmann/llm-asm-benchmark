/*
 * trmm - Compute B = alpha * A^T * B
 * A is m x m unit lower triangular (diagonal = 1, only below diagonal used)
 * B is m x n, row-major, overwritten.
 * x86-64, AVX2, System V ABI.
 */
.text
.p2align 4
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Registers:
     * rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
     * rbx = column index j
     * r12 = n & -4 (largest multiple of 4 <= n)
     * r13 = stride_A = 8*m
     * r14 = stride_B = 8*n
     * r9  = row index i
     * r8  = pointer to row i of B
     * r11 = row index k
     * r10 = pointer to row k of B
     * rax = pointer to A[k][i]
     * rcx = temporary for address calculation
     * ymm0 = alpha broadcast (4 doubles)
     * ymm2 = broadcast of A[k][i]
     * ymm3, ymm4 = temporaries
     * xmm1 = scalar A[k][i] (low lane of ymm2)
     */

    /* Compute n4 = n & -4 */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* Compute strides: stride_B = 8*n, stride_A = 8*m */
    movq    %rsi, %r14
    salq    $3, %r14                     /* stride_B = 8*n */

    movq    %rdi, %r13
    salq    $3, %r13                     /* stride_A = 8*m */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd    %xmm0, %ymm0

    /* Initialize i = 0 */
    xorq    %r9, %r9
    /* r8 = B (pointer to row 0) */
    movq    %rcx, %r8

    /* Outer loop over i */
    .p2align 4
.i_loop:
    cmpq    %rdi, %r9
    jge     .end_i_loop

    /* k = i+1 */
    leaq    1(%r9), %r11

    /* rax = A + 8*i + (i+1)*stride_A = address of A[i+1][i] */
    leaq    (%rdx,%r9,8), %rax           /* A + 8*i */
    movq    %r9, %rcx
    imulq   %r13, %rcx                   /* rcx = i * stride_A */
    addq    %rcx, %rax                   /* rax = A + 8*i + i*stride_A */
    addq    %r13, %rax                   /* rax = A + 8*i + (i+1)*stride_A */

    /* r10 = B + (i+1)*stride_B = pointer to row i+1 of B */
    movq    %r8, %r10
    addq    %r14, %r10

    /* Inner loop over k */
    .p2align 4
.k_loop:
    cmpq    %rdi, %r11
    jge     .end_k_loop

    /* Load A[k][i] into xmm1 and broadcast to ymm2 */
    vmovsd  (%rax), %xmm1
    vbroadcastsd    %xmm1, %ymm2

    /* Vector part: j = 0 to n4-1 step 4 */
    xorq    %rbx, %rbx
    .p2align 4
.j_vec_loop:
    cmpq    %r12, %rbx
    jge     .j_sca_loop

    /* Load B[i][j] */
    vmovupd (%r8,%rbx,8), %ymm3
    /* Load B[k][j] */
    vmovupd (%r10,%rbx,8), %ymm4
    /* ymm4 = A[k][i] * B[k][j] */
    vmulpd  %ymm2, %ymm4, %ymm4
    /* ymm3 = B[i][j] + ymm4 */
    vaddpd  %ymm4, %ymm3, %ymm3
    /* Store back to B[i][j] */
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .j_vec_loop

    /* Scalar part: j = n4 to n-1 */
    .p2align 4
.j_sca_loop:
    cmpq    %rsi, %rbx
    jge     .end_j_loop

    /* Load B[i][j] */
    vmovsd  (%r8,%rbx,8), %xmm3
    /* Load B[k][j] */
    vmovsd  (%r10,%rbx,8), %xmm4
    /* xmm4 = A[k][i] * B[k][j] */
    vmulsd  %xmm1, %xmm4, %xmm4
    /* xmm3 = B[i][j] + xmm4 */
    vaddsd  %xmm4, %xmm3, %xmm3
    /* Store back */
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .j_sca_loop

.end_j_loop:
    /* Next k */
    incq    %r11
    addq    %r13, %rax      /* advance A pointer by 8*m */
    addq    %r14, %r10      /* advance B row pointer by 8*n */
    jmp     .k_loop

.end_k_loop:
    /* Scale row i by alpha */
    /* Vector scale */
    xorq    %rbx, %rbx
    .p2align 4
.j_vec_scale:
    cmpq    %r12, %rbx
    jge     .j_sca_scale

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .j_vec_scale

    /* Scalar scale */
    .p2align 4
.j_sca_scale:
    cmpq    %rsi, %rbx
    jge     .end_scale

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .j_sca_scale

.end_scale:
    /* Next i */
    incq    %r9
    addq    %r14, %r8       /* advance to next row of B */
    jmp     .i_loop

.end_i_loop:
    /* Epilogue */
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
