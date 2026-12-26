.section .text
.globl trmm
.type trmm, @function
trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = m (rows of A and B)
     *   rsi = n (columns of B)
     *   xmm0 = alpha
     *   rdx = A (m x m, unit lower triangular, row-major)
     *   rcx = B (m x n, row-major, input/output)
     */

    /* Broadcast alpha to all lanes of ymm0 (vector) and keep in xmm0 (scalar) */
    vbroadcastsd    %xmm0, %ymm0

    /* Precompute constants */
    movq    %rsi, %r15            /* r15 = n */
    shlq    $3, %r15              /* r15 = stride_B = 8 * n (bytes) */
    movq    %rdi, %r14            /* r14 = m */
    shlq    $3, %r14              /* r14 = stride_A = 8 * m (bytes) */
    movq    %rsi, %r12
    andq    $-4, %r12             /* r12 = n_vec = n & -4 (vector loop limit) */

    /* Initialize row pointers and indices */
    xorq    %r9, %r9              /* r9 = i = 0 */
    movq    %rcx, %r8             /* r8 = &B[i][0] = B + i * stride_B */
    movq    %rdx, %r13            /* r13 = &A[i][i] (diagonal pointer) */

.loop_i:
    cmpq    %rdi, %r9             /* if (i >= m) break */
    jge     .end_i

    /* Vectorized column loop (j = 0; j < n_vec; j += 4) */
    xorq    %rbx, %rbx            /* rbx = j (element index) */
.loop_j_vec:
    cmpq    %r12, %rbx
    jge     .end_j_vec

    /* Load B[i][j..j+3] into ymm3 */
    vmovupd (%r8, %rbx, 8), %ymm3

    /* Initialize k-loop: k = i + 1 */
    leaq    (%r13, %r14), %rax    /* rax = &A[i+1][i] = diag_ptr + stride_A */
    leaq    (%r8, %r15), %r10     /* r10 = &B[i+1][0] = B_i + stride_B */
    movq    %r9, %r11
    incq    %r11                  /* r11 = k = i + 1 */

.loop_k:
    cmpq    %rdi, %r11            /* if (k >= m) break */
    jge     .end_k

    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd (%rax), %ymm2

    /* Load B[k][j..j+3] into ymm4 */
    vmovupd (%r10, %rbx, 8), %ymm4

    /* ymm4 = A[k][i] * B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4

    /* ymm3 += ymm4 */
    vaddpd  %ymm4, %ymm3, %ymm3

    /* Advance to next k */
    addq    %r14, %rax            /* rax += stride_A */
    addq    %r15, %r10            /* r10 += stride_B */
    incq    %r11
    jmp     .loop_k

.end_k:
    /* Scale by alpha: ymm3 = alpha * ymm3 */
    vmulpd  %ymm0, %ymm3, %ymm3

    /* Store result to B[i][j..j+3] */
    vmovupd %ymm3, (%r8, %rbx, 8)

    addq    $4, %rbx              /* j += 4 */
    jmp     .loop_j_vec

.end_j_vec:
    /* Scalar column loop (j = n_vec; j < n; j++) */
    movq    %r12, %rbx            /* rbx = j = n_vec */
.loop_j_sca:
    cmpq    %rsi, %rbx            /* if (j >= n) break */
    jge     .end_j_sca

    /* Load B[i][j] into xmm3 */
    vmovsd  (%r8, %rbx, 8), %xmm3

    /* Initialize k-loop */
    leaq    (%r13, %r14), %rax
    leaq    (%r8, %r15), %r10
    movq    %r9, %r11
    incq    %r11

.loop_k_sca:
    cmpq    %rdi, %r11
    jge     .end_k_sca

    /* Load A[k][i] into low lane of xmm2 */
    vmovsd  (%rax), %xmm2

    /* xmm4 = A[k][i] * B[k][j] */
    vmulsd  (%r10, %rbx, 8), %xmm2, %xmm4

    /* xmm3 += xmm4 */
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    %r14, %rax
    addq    %r15, %r10
    incq    %r11
    jmp     .loop_k_sca

.end_k_sca:
    /* Scale by alpha (xmm0 low lane) */
    vmulsd  %xmm0, %xmm3, %xmm3

    /* Store result */
    vmovsd  %xmm3, (%r8, %rbx, 8)

    incq    %rbx
    jmp     .loop_j_sca

.end_j_sca:
    /* Advance to next row i */
    addq    %r15, %r8             /* r8 += stride_B */
    addq    %r14, %r13            /* r13 += stride_A (move diagonal down one row) */
    addq    $8, %r13              /* r13 += 8 (move diagonal right one column) */
    incq    %r9
    jmp     .loop_i

.end_i:
    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
