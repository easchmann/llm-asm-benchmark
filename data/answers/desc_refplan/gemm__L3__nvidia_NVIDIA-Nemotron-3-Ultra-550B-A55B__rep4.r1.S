#include <linux/unistd.h>

.text
.global gemm
.type gemm, @function

gemm:
    /* Save callee-saved register */
    pushq   %rbx

    /* rbx = nj & -4  (end of vectorized column loop) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 for vector scaling */
    vbroadcastsd  %xmm1, %ymm5        /* ymm5 = [beta, beta, beta, beta] */

    /* xmm0 = alpha, xmm1 = beta are preserved for scalar code */

    /* rdi = ni (rows remaining) */
    /* rcx = C (current row of C) */
    /* r8  = A (current row of A) */
    /* r9  = B (base of B) */

.row_loop:
    testq   %rdi, %rdi
    jz      .done

    /* ---- Scale current row of C by beta ---- */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xorq    %rax, %rax
    cmpq    $0, %rbx
    je      .scale_scalar

.scale_vec:
    vmovupd (%rcx,%rax,8), %ymm3          /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3           /* * beta */
    vmovupd %ymm3, (%rcx,%rax,8)          /* store */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .scale_vec

.scale_scalar:
    /* Scalar part: j = rbx .. nj-1 */
    cmpq    %rsi, %rax
    jge     .k_loop_setup
.scale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3          /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3           /* * beta */
    vmovsd  %xmm3, (%rcx,%rax,8)          /* store */
    incq    %rax
    cmpq    %rsi, %rax
    jne     .scale_scalar_loop

.k_loop_setup:
    /* Prepare for k-loop */
    xorq    %r11, %r11                    /* k = 0 */
    movq    %r9, %r10                     /* r10 = B + k * nj*8 (starts at k=0) */

.k_loop:
    cmpq    %rdx, %r11
    jge     .next_row

    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2           /* load A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2           /* * alpha */
    vbroadcastsd %xmm2, %ymm2             /* ymm2 = [s,s,s,s] */

    /* Vector part over columns */
    xorq    %rax, %rax
    cmpq    $0, %rbx
    je      .k_scalar

.k_vec:
    vmovupd (%r10,%rax,8), %ymm3          /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3           /* * s */
    vaddpd  %ymm3, (%rcx,%rax,8), %ymm3   /* + C[i][j..j+3] */
    vmovupd %ymm3, (%rcx,%rax,8)          /* store */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .k_vec

.k_scalar:
    /* Scalar remainder */
    cmpq    %rsi, %rax
    jge     .k_advance
.k_scalar_loop:
    vmovsd  (%r10,%rax,8), %xmm3          /* B[k][j] */
    vmulsd  %xmm2, %xmm3, %xmm3           /* * s */
    vaddsd  %xmm3, (%rcx,%rax,8), %xmm3   /* + C[i][j] */
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .k_scalar_loop

.k_advance:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10           /* r10 += nj*8 (next row of B) */
    jmp     .k_loop

.next_row:
    /* Advance C row pointer by nj*8 */
    leaq    (%rcx,%rsi,8), %rcx
    /* Advance A row pointer by nk*8 */
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .row_loop

.done:
    vzeroupper
    popq    %rbx
    ret

.size gemm, .-gemm
