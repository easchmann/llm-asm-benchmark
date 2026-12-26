/* gemm.S - x86-64 AVX implementation of C = alpha*A*B + beta*C */
#include <linux/errno.h>  /* for ENOSYS, not used but good practice */

.section .text
.global gemm
.type gemm, @function
.align 16
gemm:
    /* Registers on entry (System V AMD64):
     * rdi = ni, rsi = nj, rdx = nk
     * rcx = C, r8 = A, r9 = B
     * xmm0 = alpha, xmm1 = beta
     * All others caller-saved except rbx, rbp, r12-r15.
     */

    pushq   %rbx                    /* rbx is callee-saved */
    movq    %rsi, %rbx              /* rbx = nj */
    andq    $-4, %rbx               /* rbx = nj & -4 (end of vector part) */

    /* Broadcast beta to ymm5 for vector scaling */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = {beta, beta, beta, beta} */

    /* rdi = remaining rows (ni) */
    testq   %rdi, %rdi
    jz      .L_return               /* ni == 0, nothing to do */

.L_row_loop:
    /* ---- Scale current row of C by beta ---- */
    xorl    %eax, %eax              /* j = 0 */

    /* Vector part: j < rbx */
    testq   %rbx, %rbx
    jz      .L_scale_scalar
.L_scale_vector:
    vmovupd (%rcx,%rax,8), %ymm3    /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3     /* multiply by beta */
    vmovupd %ymm3, (%rcx,%rax,8)    /* store back */
    addq    $4, %rax                /* j += 4 */
    cmpq    %rbx, %rax
    jl      .L_scale_vector

    /* Scalar part: remaining columns */
.L_scale_scalar:
    cmpq    %rsi, %rax
    jge     .L_scale_done
.L_scale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3    /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3     /* multiply by beta */
    vmovsd  %xmm3, (%rcx,%rax,8)    /* store back */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_scale_scalar_loop

.L_scale_done:
    /* ---- Accumulate alpha * A * B ---- */
    xorq    %r11, %r11              /* k = 0 */
    movq    %r9, %r10               /* r10 = pointer to current row of B (starts at B) */

    testq   %rdx, %rdx
    jz      .L_k_done               /* nk == 0 */

.L_k_loop:
    /* Load A[i][k], multiply by alpha, broadcast to ymm2 */
    vmovsd  (%r8,%r11,8), %xmm2     /* xmm2 = A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = {alpha*A[i][k], ...} */

    /* Vector part over columns */
    xorl    %eax, %eax              /* j = 0 */
    testq   %rbx, %rbx
    jz      .L_k_scalar
.L_k_vector:
    vmovupd (%rcx,%rax,8), %ymm3    /* load C[i][j..j+3] */
    vmovupd (%r10,%rax,8), %ymm4    /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4     /* ymm4 = alpha*A[i][k] * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3     /* ymm3 = C + alpha*A*B */
    vmovupd %ymm3, (%rcx,%rax,8)    /* store back to C */
    addq    $4, %rax                /* j += 4 */
    cmpq    %rbx, %rax
    jl      .L_k_vector

    /* Scalar part over remaining columns */
.L_k_scalar:
    cmpq    %rsi, %rax
    jge     .L_k_scalar_done
.L_k_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3    /* load C[i][j] */
    vmovsd  (%r10,%rax,8), %xmm4    /* load B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4     /* xmm4 = alpha*A[i][k] * B[k][j] */
    vaddsd  %xmm4, %xmm3, %xmm3     /* xmm3 = C + alpha*A*B */
    vmovsd  %xmm3, (%rcx,%rax,8)    /* store back */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_k_scalar_loop

.L_k_scalar_done:
    /* Next k */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     /* r10 += 8*nj (next row of B) */
    cmpq    %rdx, %r11
    jl      .L_k_loop

.L_k_done:
    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx     /* C += 8*nj */
    leaq    (%r8,%rdx,8), %r8       /* A += 8*nk */

    decq    %rdi                    /* ni-- */
    jnz     .L_row_loop

.L_return:
    vzeroupper
    popq    %rbx
    ret

.size gemm, .-gemm
