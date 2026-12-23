#include <stddef.h>

/*
 * gemm: matrix multiplication C = beta*C + alpha*A*B
 * All matrices are stored in row-major order.
 * A: ni x nk
 * B: nk x nj
 * C: ni x nj
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8 = C
 *   r9 = A
 *   [rsp+8] = B
 */

.text
.align 16
.globl gemm
.type gemm, @function
gemm:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ------------------------------------------------------------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* -------------------------------------------------------------
     * Argument registers:
     *   %rdi = ni
     *   %rsi = nj
     *   %rdx = nk
     *   %xmm0 = alpha
     *   %xmm1 = beta
     *   %r8  = C
     *   %r9  = A
     *   B is at 8(%rbp)  (since we pushed rbp + 5 registers = 48 bytes, but
     *   the return address is at 8(%rbp) before push rbp, after push rbp
     *   return address is at 16(%rbp)? Let's just use the standard way:
     *   After pushing rbp, rsp = rbp. The first stack argument is at 16(%rbp).
     *   Actually, after push %rbp, %rsp = %rbp.
     *   Then we push 5 registers: %rbx, %r12, %r13, %r14, %r15 -> 40 bytes.
     *   So stack pointer is %rbp - 40.
     *   The return address is at 8(%rbp).
     *   The first stack argument (B) is at 16(%rbp).
     * ------------------------------------------------------------- */
    movq    16(%rbp), %r10          /* %r10 = B */

    /* -------------------------------------------------------------
     * Save scalar arguments to stack for later use
     * ------------------------------------------------------------- */
    subq    $64, %rsp               /* allocate space for spilled args and loop vars */
    movq    %rdi, 0(%rsp)           /* ni */
    movq    %rsi, 8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %r8, 24(%rsp)           /* C */
    movq    %r9, 32(%rsp)           /* A */
    movq    %r10, 40(%rsp)          /* B */
    movsd   %xmm0, 48(%rsp)         /* alpha */
    movsd   %xmm1, 56(%rsp)         /* beta */

    /* -------------------------------------------------------------
     * Broadcast alpha and beta to YMM registers
     * ------------------------------------------------------------- */
    vbroadcastsd 48(%rsp), %ymm4    /* ymm4 = alpha (4 copies) */
    vbroadcastsd 56(%rsp), %ymm5    /* ymm5 = beta  (4 copies) */

    /* -------------------------------------------------------------
     * Outer loop over i (rows of A and C)
     * ------------------------------------------------------------- */
    xorq    %r12, %r12              /* i = 0 */
.L_loop_i:
    cmpq    0(%rsp), %r12           /* compare i with ni */
    jge     .L_end_i

    /* -------------------------------------------------------------
     * Middle loop over j (columns of B and C), step 4
     * ------------------------------------------------------------- */
    xorq    %r13, %r13              /* j = 0 */
.L_loop_j:
    cmpq    8(%rsp), %r13           /* compare j with nj */
    jge     .L_end_j

    /* -------------------------------------------------------------
     * Compute C[i][j:j+3] = beta * C[i][j:j+3]
     * ------------------------------------------------------------- */
    movq    24(%rsp), %r14          /* C base */
    movq    0(%rsp), %rax           /* ni (for stride) */
    imulq   %r12, %rax              /* i * ni? No, C is ni x nj, row-major: C[i*nj + j] */
    movq    8(%rsp), %rcx           /* nj */
    imulq   %r12, %rcx              /* i * nj */
    addq    %r13, %rcx              /* i*nj + j */
    leaq    (%r14,%rcx,8), %r14     /* &C[i*nj + j] */

    /* Load 4 doubles from C (may be partial at end) */
    vmovupd (%r14), %ymm0           /* load C[i][j:j+3] */
    vmulpd  %ymm5, %ymm0, %ymm0     /* ymm0 = beta * C[i][j:j+3] */

    /* -------------------------------------------------------------
     * Inner loop over k (columns of A / rows of B)
     * ------------------------------------------------------------- */
    xorq    %r15, %r15              /* k = 0 */
.L_loop_k:
    cmpq    16(%rsp), %r15          /* compare k with nk */
    jge     .L_end_k

    /* Load A[i][k] (scalar) and broadcast to ymm */
    movq    32(%rsp), %rax          /* A base */
    movq    16(%rsp), %rcx          /* nk */
    imulq   %r12, %rcx              /* i * nk */
    addq    %r15, %rcx              /* i*nk + k */
    vmovsd  (%rax,%rcx,8), %xmm1    /* load A[i][k] */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = A[i][k] (4 copies) */

    /* Load B[k][j:j+3] (4 doubles) */
    movq    40(%rsp), %rax          /* B base */
    movq    8(%rsp), %rcx           /* nj */
    imulq   %r15, %rcx              /* k * nj */
    addq    %r13, %rcx              /* k*nj + j */
    vmovupd (%rax,%rcx,8), %ymm2    /* load B[k][j:j+3] */

    /* FMA: ymm0 += alpha * ymm1 * ymm2 */
    vmulpd  %ymm4, %ymm1, %ymm3     /* ymm3 = alpha * A[i][k] */
    vfmadd231pd %ymm2, %ymm3, %ymm0 /* ymm0 += ymm3 * B[k][j:j+3] */

    incq    %r15                    /* k++ */
    jmp     .L_loop_k
.L_end_k:

    /* -------------------------------------------------------------
     * Store result back to C[i][j:j+3]
     * ------------------------------------------------------------- */
    vmovupd %ymm0, (%r14)

    addq    $4, %r13                /* j += 4 */
    jmp     .L_loop_j
.L_end_j:

    incq    %r12                    /* i++ */
    jmp     .L_loop_i
.L_end_i:

    /* -------------------------------------------------------------
     * Epilogue: restore registers and return
     * ------------------------------------------------------------- */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm

