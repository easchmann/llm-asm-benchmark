/*
 * trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular (row-major, only strictly lower part used)
 * B is m x n (row-major, overwritten)
 * System V AMD64 calling convention: m in rdi, n in rsi, alpha in xmm0, A in rdx, B in rcx
 * Uses AVX (256-bit) instructions.
 */
.globl trmm
.type trmm, @function
trmm:
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* r12 = n rounded down to a multiple of 4 (vector loop bound) */
    mov %rsi, %r12
    and $~3, %r12

    /* Strides in bytes: r13 = 8*n (ldb), r14 = 8*m (lda) */
    lea (,%rsi,8), %r13
    lea (,%rdi,8), %r14

    /* i = 0, row pointer for B[i] */
    xor %r9, %r9
    mov %rcx, %r8

.L_outer:
    /* Exit outer loop when i >= m */
    cmp %rdi, %r9
    jge .L_done

    /* Prepare first k = i+1 */
    mov %r9, %rbx
    inc %rbx                    /* rbx = i+1 */

    /* r10 = B + stride_B * k */
    mov %rbx, %r10
    imul %r13, %r10
    add %rcx, %r10

    /* rax = A + stride_A * k + 8*i */
    mov %rbx, %rax
    imul %r14, %rax
    add %rdx, %rax
    lea (%rax,%r9,8), %rax

    /* r11 = k */
    mov %rbx, %r11

.L_k_loop:
    /* Exit inner loop when k >= m */
    cmp %rdi, %r11
    jge .L_k_done

    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd (%rax), %ymm2

    /* Vectorized update over columns j = 0 .. r12-1 step 4 */
    xor %rbx, %rbx
.L_j_vec:
    vmovupd (%r8,%rbx,8), %ymm3          /* load B[i][j:j+3] */
    vmovupd (%r10,%rbx,8), %ymm4         /* load B[k][j:j+3] */
    vmulpd %ymm2, %ymm4, %ymm4           /* ymm4 = A[k][i] * B[k][j:j+3] */
    vaddpd %ymm4, %ymm3, %ymm3           /* ymm3 = B[i][j:j+3] + ymm4 */
    vmovupd %ymm3, (%r8,%rbx,8)          /* store back to B[i][j:j+3] */
    add $4, %rbx
    cmp %r12, %rbx
    jl .L_j_vec

    /* Scalar tail for columns j = r12 .. n-1 */
.L_j_scalar:
    vmovsd (%r8,%rbx,8), %xmm3           /* load B[i][j] */
    vmovsd (%r10,%rbx,8), %xmm4          /* load B[k][j] */
    vmulsd %xmm2, %xmm4, %xmm4           /* xmm4 = A[k][i] * B[k][j] */
    vaddsd %xmm4, %xmm3, %xmm3           /* xmm3 = B[i][j] + xmm4 */
    vmovsd %xmm3, (%r8,%rbx,8)           /* store back */
    inc %rbx
    cmp %rsi, %rbx
    jl .L_j_scalar

    /* Advance to next k */
    add %r13, %r10        /* r10 += stride_B (next row of B) */
    add %r14, %rax        /* rax += stride_A (next row of A, same column i) */
    inc %r11
    jmp .L_k_loop

.L_k_done:
    /* Scale row i by alpha */
    xor %rbx, %rbx
.L_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    cmp %r12, %rbx
    jl .L_scale_vec

.L_scale_scalar:
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    cmp %rsi, %rbx
    jl .L_scale_scalar

    /* Advance to next row i */
    add %r13, %r8         /* r8 += stride_B */
    inc %r9
    jmp .L_outer

.L_done:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
