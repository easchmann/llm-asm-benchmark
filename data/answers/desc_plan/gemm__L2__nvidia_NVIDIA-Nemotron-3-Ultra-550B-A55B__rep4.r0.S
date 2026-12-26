/*
 * gemm: C = alpha * A * B + beta * C
 * A: ni x nk, B: nk x nj, C: ni x nj (all row-major, double)
 * System V AMD64 ABI, AVX2
 */
#include <sys/asm.h>

.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Move arguments into callee-saved registers ---------- */
    movq    %rdi, %rbx        /* RBX = ni */
    movq    %rsi, %r13        /* R13 = nj */
    movq    %rdx, %r12        /* R12 = nk */
    movq    %rcx, %rbp        /* RBP = C (base) */
    /* R8  = A (base), R9 = B (base) - already in caller-saved regs */

    /* ---------- Compute strides (bytes) ---------- */
    leaq    (%r12,%r12,3), %r14       /* R14 = nk * 4 */
    shlq    $1, %r14                  /* R14 = nk * 8 = lda */
    leaq    (%r13,%r13,3), %r15       /* R15 = nj * 4 */
    shlq    $1, %r15                  /* R15 = nj * 8 = ldb = ldc */

    /* ---------- Broadcast alpha and beta to YMM registers ---------- */
    vbroadcastsd    %xmm0, %ymm0      /* YMM0 = alpha (4 copies) */
    vbroadcastsd    %xmm1, %ymm1      /* YMM1 = beta  (4 copies) */
    /* Keep scalar alpha in xmm0, beta in xmm1 for scalar path */

    /* ---------- Initialise row pointers ---------- */
    movq    %r8, %r10                 /* R10 = A_row = A */
    movq    %rbp, %r11                /* R11 = C_row = C */

    /* ---------- Outer loop over i (rows of A and C) ---------- */
    xorq    %rax, %rax                /* RAX = i = 0 */

.loop_i:
    cmpq    %rbx, %rax
    jge     .end_i                    /* if (i >= ni) exit */

    /* ---------- Middle loop over j (columns of B and C) ---------- */
    xorq    %rcx, %rcx                /* RCX = j = 0 */

.loop_j:
    cmpq    %r13, %rcx
    jge     .end_j                    /* if (j >= nj) done with this row */

    /* Check if we have at least 4 columns remaining for vector path */
    leaq    4(%rcx), %r8              /* R8 = j + 4 */
    cmpq    %r13, %r8
    jg      .scalar_j                 /* if (j+4 > nj) go scalar remainder */

    /* ---------- Vector path: process 4 columns at a time ---------- */
    movq    %r10, %rdi                /* RDI = A_ptr = A_row */
    leaq    (%r9,%rcx,8), %rsi        /* RSI = B_ptr = B + j*8 */
    leaq    (%r11,%rcx,8), %rdx       /* RDX = C_ptr = C_row + j*8 */

    /* Load current C chunk (4 doubles) */
    vmovupd (%rdx), %ymm2

    /* Scale by beta: YMM2 = beta * C_chunk */
    vmulpd  %ymm1, %ymm2, %ymm2

    /* Inner loop over k */
    xorq    %r8, %r8                  /* R8 = k = 0 */

.loop_k_vec:
    cmpq    %r12, %r8
    jge     .end_k_vec                /* if (k >= nk) done */

    /* Load A[i][k] (scalar) */
    vmovsd  (%rdi), %xmm3             /* XMM3 = A[i][k] */

    /* Compute alpha * A[i][k] and broadcast to YMM3 */
    vmulsd  %xmm0, %xmm3, %xmm3       /* XMM3 = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm3         /* YMM3 = broadcast(alpha*A) */

    /* Load B[k][j:j+3] (4 doubles) */
    vmovupd (%rsi), %ymm4

    /* FMA: YMM2 += YMM3 * YMM4 */
    vfmadd231pd %ymm3, %ymm4, %ymm2

    /* Advance pointers for next k */
    addq    $8, %rdi                  /* A_ptr += 8 */
    addq    %r15, %rsi                /* B_ptr += ldb */
    incq    %r8
    jmp     .loop_k_vec

.end_k_vec:
    /* Store updated C chunk */
    vmovupd %ymm2, (%rdx)

    /* Advance j by 4 */
    addq    $4, %rcx
    jmp     .loop_j

    /* ---------- Scalar remainder path: process 1 column ---------- */
.scalar_j:
    leaq    (%r11,%rcx,8), %rdx       /* RDX = C_ptr = C_row + j*8 */

    /* Load C scalar */
    vmovsd  (%rdx), %xmm2

    /* Scale by beta */
    vmulsd  %xmm1, %xmm2, %xmm2       /* XMM2 = beta * C */

    /* Inner loop over k (scalar) */
    movq    %r10, %rdi                /* RDI = A_ptr = A_row */
    leaq    (%r9,%rcx,8), %rsi        /* RSI = B_ptr = B + j*8 */
    xorq    %r8, %r8                  /* R8 = k = 0 */

.loop_k_scl:
    cmpq    %r12, %r8
    jge     .end_k_scl                /* if (k >= nk) done */

    /* Load A[i][k] */
    vmovsd  (%rdi), %xmm3             /* XMM3 = A[i][k] */

    /* Compute alpha * A[i][k] */
    vmulsd  %xmm0, %xmm3, %xmm3       /* XMM3 = alpha * A */

    /* Load B[k][j] */
    vmovsd  (%rsi), %xmm4

    /* FMA: XMM2 += XMM3 * XMM4 */
    vfmadd231sd %xmm3, %xmm4, %xmm2

    /* Advance pointers */
    addq    $8, %rdi                  /* A_ptr += 8 */
    addq    %r15, %rsi                /* B_ptr += ldb */
    incq    %r8
    jmp     .loop_k_scl

.end_k_scl:
    /* Store updated C scalar */
    vmovsd  %xmm2, (%rdx)

    /* Advance j by 1 */
    incq    %rcx
    jmp     .loop_j

.end_j:
    /* ---------- Advance to next row ---------- */
    addq    %r14, %r10                /* A_row += lda */
    addq    %r15, %r11                /* C_row += ldc */
    incq    %rax
    jmp     .loop_i

.end_i:
    /* ---------- Epilogue: restore callee-saved registers ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
