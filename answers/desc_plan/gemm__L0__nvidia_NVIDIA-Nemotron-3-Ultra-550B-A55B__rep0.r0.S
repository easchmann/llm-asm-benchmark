/* gemm.S - AVX2 implementation of gemm */
/* Computes C = beta*C + alpha*A*B for row-major matrices */
/* void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) */

#include <linux/unistd.h>

.text
.global gemm
.type gemm, @function
.align 16

gemm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx            /* save RBX (base_A) */
    pushq   %rbp            /* save RBP (base_B) */
    pushq   %r12            /* save R12 (ni) */
    pushq   %r13            /* save R13 (nj) */
    pushq   %r14            /* save R14 (nk) */
    pushq   %r15            /* save R15 (base_C) */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12      /* R12 = ni */
    movq    %rsi, %r13      /* R13 = nj */
    movq    %rdx, %r14      /* R14 = nk */
    movq    %rcx, %r15      /* R15 = base_C */
    movq    %r8,  %rbx      /* RBX = base_A */
    movq    %r9,  %rbp      /* RBP = base_B */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* YMM0 = alpha (all 4 lanes) */
    vbroadcastsd  %xmm1, %ymm1        /* YMM1 = beta (all 4 lanes) */

    /* Compute nj_vec_bytes = (nj & -4) * 8 */
    movq    %r13, %r10                /* R10 = nj */
    andq    $-4, %r10                 /* R10 = nj & -4 (multiple of 4) */
    shlq    $3, %r10                  /* R10 = nj_vec_bytes (bytes) */

    /* Initialize row pointers */
    movq    %r15, %rax                /* RAX = C_row = base_C */
    movq    %rbx, %rdx                /* RDX = A_row = base_A */
    xorq    %rdi, %rdi                /* RDI = i = 0 */

    /* ================================================================
     * Outer loop: for (i = 0; i < ni; i++)
     * ================================================================ */
.outer_loop:
    /* ---- Scale row i of C by beta (vectorized) ---- */
    xorq    %rcx, %rcx                /* RCX = byte offset = 0 */

.vec_scale_loop:
    cmpq    %r10, %rcx                /* compare offset with nj_vec_bytes */
    jge     .scalar_scale_loop        /* if offset >= nj_vec_bytes, go scalar */

    vmovupd (%rax,%rcx), %ymm2        /* load 4 doubles from C */
    vmulpd  %ymm1, %ymm2, %ymm2       /* multiply by beta */
    vmovupd %ymm2, (%rax,%rcx)        /* store back to C */
    addq    $32, %rcx                 /* advance by 32 bytes (4 doubles) */
    jmp     .vec_scale_loop

.scalar_scale_loop:
    /* Scalar cleanup for remaining elements (nj % 4) */
    /* R8 = element index = RCX / 8 */
    movq    %rcx, %r8
    shrq    $3, %r8                   /* R8 = RCX / 8 (element index) */

.scalar_scale_elem:
    cmpq    %r13, %r8                 /* compare with nj */
    jge     .scale_done               /* if done, exit scalar loop */

    vmovsd  (%rax,%r8,8), %xmm2       /* load C[i*nj + j] */
    vmulsd  %xmm1, %xmm2, %xmm2       /* multiply by beta (low lane of YMM1) */
    vmovsd  %xmm2, (%rax,%r8,8)       /* store back */
    incq    %r8
    jmp     .scalar_scale_elem

.scale_done:
    /* ---- Middle loop: for (k = 0; k < nk; k++) ---- */
    xorq    %rsi, %rsi                /* RSI = k = 0 */
    movq    %rbp, %r11                /* R11 = B_row = base_B */

.middle_loop:
    /* Load A[i*nk + k], broadcast to YMM2, multiply by alpha */
    vbroadcastsd (%rdx,%rsi,8), %ymm2     /* broadcast A_ik to all 4 lanes */
    vmulpd       %ymm0, %ymm2, %ymm2      /* YMM2 = alpha * A_ik (all lanes) */

    /* ---- Inner loop: for (j = 0; j < nj; j++) vectorized ---- */
    xorq    %rcx, %rcx                /* RCX = byte offset = 0 */

.vec_inner_loop:
    cmpq    %r10, %rcx                /* compare with nj_vec_bytes */
    jge     .scalar_inner_loop        /* if done, go scalar */

    vmovupd (%r11,%rcx), %ymm3        /* load B[k*nj + j : j+3] */
    vmovupd (%rax,%rcx), %ymm4        /* load C[i*nj + j : j+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm4   /* YMM4 = YMM4 + YMM2 * YMM3 (C += alpha*A_ik*B) */
    vmovupd %ymm4, (%rax,%rcx)        /* store updated C */
    addq    $32, %rcx                 /* advance by 32 bytes */
    jmp     .vec_inner_loop

.scalar_inner_loop:
    /* Scalar cleanup for remaining elements */
    movq    %rcx, %r8
    shrq    $3, %r8                   /* R8 = element index */

.scalar_inner_elem:
    cmpq    %r13, %r8                 /* compare with nj */
    jge     .inner_done               /* if done, exit */

    vmovsd  (%r11,%r8,8), %xmm3       /* load B element */
    vmovsd  (%rax,%r8,8), %xmm4       /* load C element */
    vmulsd  %xmm2, %xmm3, %xmm3       /* multiply by alpha*A_ik (low lane of YMM2) */
    vaddsd  %xmm3, %xmm4, %xmm4       /* add to C */
    vmovsd  %xmm4, (%rax,%r8,8)       /* store back */
    incq    %r8
    jmp     .scalar_inner_elem

.inner_done:
    /* Advance k: k++, B_row += nj*8 */
    incq    %rsi
    leaq    (%r11,%r13,8), %r11       /* R11 += nj * 8 */
    cmpq    %r14, %rsi                /* compare k with nk */
    jl      .middle_loop              /* if k < nk, continue middle loop */

    /* ---- Advance to next row i ---- */
    incq    %rdi                      /* i++ */
    leaq    (%rax,%r13,8), %rax       /* C_row += nj * 8 */
    leaq    (%rdx,%r14,8), %rdx       /* A_row += nk * 8 */
    cmpq    %r12, %rdi                /* compare i with ni */
    jl      .outer_loop               /* if i < ni, continue outer loop */

    /* ================================================================
     * Epilogue: restore callee-saved registers and return
     * ================================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
