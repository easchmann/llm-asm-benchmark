/* gemm.S – AVX2 implementation of C = alpha*A*B + beta*C
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64 ABI argument order:
 *   RDI = ni, RSI = nj, RDX = nk,
 *   XMM0 = alpha, XMM1 = beta,
 *   RCX = C, R8 = A, R9 = B
 */

#include <asm/unistd.h>      /* not strictly needed, but good practice */

.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    /* ---------- prologue: save callee-saved registers ---------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- move arguments into dedicated registers ---------- */
    movq    %rdi, %r15          /* R15 = ni */
    movq    %rsi, %r14          /* R14 = nj */
    movq    %rdx, %r13          /* R13 = nk */
    movq    %rcx, %r12          /* R12 = C base */
    movq    %r8,  %r11          /* R11 = A base */
    movq    %r9,  %r10          /* R10 = B base */

    /* broadcast alpha and beta to full YMM registers */
    vbroadcastsd  %xmm0, %ymm0          /* YMM0 = alpha  (4 copies) */
    vbroadcastsd  %xmm1, %ymm1          /* YMM1 = beta   (4 copies) */

    /* ---------- outer loop over i (rows of A and C) ---------- */
    xorq    %rax, %rax          /* i = 0 */
.L_i_loop:
    cmpq    %r15, %rax
    jge     .L_i_done

    /* base_C_i = C + i * nj * 8 */
    leaq    (%r12,%rax,8), %rbx         /* rbx = C + i*8 */
    imulq   %r14, %rbx                  /* rbx = C + i*nj*8 (since rbx was C+i*8, but we need i*nj*8) */
    /* Actually, better: rbx = r12 + rax * r14 * 8 */
    movq    %r12, %rbx
    imulq   $8, %r14, %r9               /* r9 = nj*8 */
    imulq   %rax, %r9, %rbx             /* rbx = i * nj * 8 */
    addq    %r12, %rbx                  /* rbx = C + i*nj*8 */

    /* base_A_i = A + i * nk * 8 */
    movq    %r11, %rbp
    imulq   $8, %r13, %r9               /* r9 = nk*8 */
    imulq   %rax, %r9, %rbp             /* rbp = i * nk * 8 */
    addq    %r11, %rbp                  /* rbp = A + i*nk*8 */

    /* ---------- scale row C[i][:] by beta ---------- */
    /* vector part: process 4 doubles per iteration */
    xorq    %rdx, %rdx                  /* j = 0 */
    movq    %r14, %rsi                  /* rsi = nj */
    shrq    $2, %rsi                    /* rsi = nj/4 (vector iterations) */
    testq   %rsi, %rsi
    jz      .L_beta_scalar

.L_beta_vec:
    vmovupd (%rbx,%rdx,8), %ymm4        /* load C[i][j:j+4] */
    vmulpd  %ymm1, %ymm4, %ymm4         /* ymm4 = beta * ymm4 */
    vmovupd %ymm4, (%rbx,%rdx,8)        /* store back */
    addq    $4, %rdx
    decq    %rsi
    jnz     .L_beta_vec

.L_beta_scalar:
    /* remainder: nj % 4 elements */
    movq    %r14, %rsi
    andq    $3, %rsi                    /* rsi = nj % 4 */
    testq   %rsi, %rsi
    jz      .L_k_loop_entry

.L_beta_scalar_loop:
    vmovsd  (%rbx,%rdx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rdx,8)
    incq    %rdx
    decq    %rsi
    jnz     .L_beta_scalar_loop

    /* ---------- loop over k (columns of A / rows of B) ---------- */
.L_k_loop_entry:
    xorq    %rcx, %rcx                  /* k = 0 */
.L_k_loop:
    cmpq    %r13, %rcx
    jge     .L_k_done

    /* load A[i][k] and broadcast to YMM2, then multiply by alpha */
    vmovsd  (%rbp,%rcx,8), %xmm2        /* load A[i][k] */
    vbroadcastsd %xmm2, %ymm2           /* broadcast to 4 lanes */
    vmulpd  %ymm0, %ymm2, %ymm2         /* ymm2 = alpha * A[i][k] */

    /* base_B_k = B + k * nj * 8 */
    movq    %r10, %r8
    imulq   %rcx, %r9, %r8              /* r9 still holds nj*8 from earlier */
    addq    %r10, %r8                   /* r8 = B + k*nj*8 */

    /* ---------- inner loop over j (columns of B and C) ---------- */
    xorq    %rdx, %rdx                  /* j = 0 */
    movq    %r14, %rsi
    shrq    $2, %rsi                    /* rsi = nj/4 */
    testq   %rsi, %rsi
    jz      .L_k_inner_scalar

.L_k_inner_vec:
    vmovupd (%r8,%rdx,8), %ymm3         /* load B[k][j:j+4] */
    vmovupd (%rbx,%rdx,8), %ymm4        /* load C[i][j:j+4] */
    vfmadd231pd %ymm3, %ymm2, %ymm4     /* ymm4 = ymm4 + ymm2 * ymm3 */
    vmovupd %ymm4, (%rbx,%rdx,8)        /* store C[i][j:j+4] */
    addq    $4, %rdx
    decq    %rsi
    jnz     .L_k_inner_vec

.L_k_inner_scalar:
    movq    %r14, %rsi
    andq    $3, %rsi                    /* rsi = nj % 4 */
    testq   %rsi, %rsi
    jz      .L_k_next

.L_k_inner_scalar_loop:
    vmovsd  (%r8,%rdx,8), %xmm3         /* B[k][j] */
    vmovsd  (%rbx,%rdx,8), %xmm4        /* C[i][j] */
    vmulsd  %xmm2, %xmm3, %xmm3         /* xmm3 = alpha*A[i][k] * B[k][j] */
    vaddsd  %xmm3, %xmm4, %xmm4         /* xmm4 = C[i][j] + ... */
    vmovsd  %xmm4, (%rbx,%rdx,8)        /* store */
    incq    %rdx
    decq    %rsi
    jnz     .L_k_inner_scalar_loop

.L_k_next:
    incq    %rcx
    jmp     .L_k_loop

.L_k_done:
    /* ---------- next i ---------- */
    incq    %rax
    jmp     .L_i_loop

.L_i_done:
    /* ---------- epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
