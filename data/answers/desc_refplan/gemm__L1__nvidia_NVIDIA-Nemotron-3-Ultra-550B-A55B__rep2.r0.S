#include <linux/unistd.h>

.text
.global gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved registers */
    pushq %rbx

    /* Registers on entry (System V AMD64):
       rdi = ni, rsi = nj, rdx = nk
       xmm0 = alpha, xmm1 = beta
       rcx = C, r8 = A, r9 = B
    */

    /* rbx = nj & -4  (end of vectorized column loop) */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* Broadcast beta to all lanes of ymm5 for vector scaling */
    vbroadcastsd %xmm1, %ymm5

    /* Outer loop over rows i (rdi = remaining rows) */
    testq %rdi, %rdi
    jz .L_done

.L_row_loop:
    /* Scale current row of C by beta */
    /* Vectorized part: j = 0 .. rbx-1 step 4 */
    xorq %rax, %rax                 /* j = 0 */
    testq %rbx, %rbx
    jz .L_beta_scalar
.L_beta_vec:
    vmovupd (%rcx,%rax,8), %ymm3    /* load C[i][j..j+3] */
    vmulpd %ymm5, %ymm3, %ymm3      /* multiply by beta */
    vmovupd %ymm3, (%rcx,%rax,8)    /* store back */
    addq $4, %rax
    cmpq %rbx, %rax
    jne .L_beta_vec

    /* Scalar part: j = rbx .. nj-1 */
.L_beta_scalar:
    cmpq %rsi, %rax
    jge .L_beta_done
.L_beta_scalar_loop:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jne .L_beta_scalar_loop
.L_beta_done:

    /* Inner loop over k */
    xorq %r11, %r11                 /* k = 0 */
    movq %r9, %r10                  /* r10 = B (row 0) */
    testq %rdx, %rdx
    jz .L_k_done

.L_k_loop:
    /* s = alpha * A[i][k] */
    movsd (%r8,%r11,8), %xmm2       /* load A[i][k] */
    mulsd %xmm0, %xmm2              /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2       /* broadcast to ymm2 for vector part */

    /* Vectorized update: C[i][j..j+3] += s * B[k][j..j+3] */
    xorq %rax, %rax                 /* j = 0 */
    testq %rbx, %rbx
    jz .L_k_scalar
.L_k_vec:
    vmovupd (%r10,%rax,8), %ymm3    /* load B[k][j..j+3] */
    vmulpd %ymm2, %ymm3, %ymm3      /* ymm3 = s * B[k][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm4    /* load C[i][j..j+3] */
    vaddpd %ymm3, %ymm4, %ymm4      /* ymm4 += ymm3 */
    vmovupd %ymm4, (%rcx,%rax,8)    /* store C[i][j..j+3] */
    addq $4, %rax
    cmpq %rbx, %rax
    jne .L_k_vec

    /* Scalar update for remaining columns */
.L_k_scalar:
    cmpq %rsi, %rax
    jge .L_k_scalar_done
.L_k_scalar_loop:
    movsd (%r10,%rax,8), %xmm3      /* load B[k][j] */
    mulsd %xmm2, %xmm3              /* xmm3 = s * B[k][j] */
    movsd (%rcx,%rax,8), %xmm4      /* load C[i][j] */
    addsd %xmm3, %xmm4              /* C[i][j] += ... */
    movsd %xmm4, (%rcx,%rax,8)      /* store */
    incq %rax
    cmpq %rsi, %rax
    jne .L_k_scalar_loop
.L_k_scalar_done:

    /* Next k */
    incq %r11
    /* advance r10 to next row of B: r10 += 8 * nj */
    leaq (%r10,%rsi,8), %r10
    cmpq %rdx, %r11
    jne .L_k_loop

.L_k_done:
    /* Advance to next row of C and A */
    /* rcx += 8 * nj */
    leaq (%rcx,%rsi,8), %rcx
    /* r8 += 8 * nk */
    leaq (%r8,%rdx,8), %r8

    /* Next row */
    decq %rdi
    jne .L_row_loop

.L_done:
    vzeroupper
    popq %rbx
    ret

.size gemm, .-gemm
