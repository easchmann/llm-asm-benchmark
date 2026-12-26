/* gemm.S - AVX2 implementation of C = beta*C + alpha*A*B
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * System V AMD64 ABI, GNU assembler AT&T syntax
 */

#include <stddef.h>

.text
.global gemm
.type gemm, @function
.align 16
gemm:
    /* Prologue: save callee-saved registers (6 * 8 = 48 bytes, keeps 16-byte alignment) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move integer/pointer arguments to callee-saved registers */
    movq    %rdi, %r12        /* R12 = ni */
    movq    %rsi, %r13        /* R13 = nj */
    movq    %rdx, %r14        /* R14 = nk */
    movq    %rcx, %r15        /* R15 = base_C (C) */
    movq    %r8,  %rbx        /* RBX = base_A (A) */
    movq    %r9,  %rbp        /* RBP = base_B (B) */

    /* Broadcast alpha (XMM0) and beta (XMM1) to full YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* YMM0 = alpha in all 4 lanes */
    vbroadcastsd  %xmm1, %ymm1        /* YMM1 = beta  in all 4 lanes */

    /* Compute strides in bytes: lda = nk*8, ldb = ldc = nj*8 */
    movq    %r14, %r8                 /* R8 = nk */
    shlq    $3, %r8                   /* R8 = lda = nk * 8 */
    movq    %r13, %r9                 /* R9 = nj */
    shlq    $3, %r9                   /* R9 = ldb = ldc = nj * 8 */

    /* nj4 = nj rounded down to multiple of 4 */
    movq    %r13, %r11                /* R11 = nj */
    andq    $-4, %r11                 /* R11 = nj4 */

    /* Initialize row pointers for first row (i = 0) */
    movq    %r15, %rsi                /* RSI = C_row = base_C */
    movq    %rbx, %rdi                /* RDI = A_row = base_A */

    /* Outer loop over i (rows of A and C) */
    xorq    %rax, %rax                /* RAX = i = 0 */
.loop_i:
    cmpq    %r12, %rax
    jge     .done_i

    /* Middle loop over j in chunks of 4 (vectorized) */
    xorq    %rcx, %rcx                /* RCX = j_chunk = 0 */
.loop_j_vec:
    cmpq    %r11, %rcx
    jge     .loop_j_scalar

    /* Load C[i, j_chunk] (4 doubles) */
    vmovupd (%rsi,%rcx,8), %ymm4      /* YMM4 = C[i, j_chunk..j_chunk+3] */

    /* Scale by beta: C *= beta */
    vmulpd  %ymm1, %ymm4, %ymm4       /* YMM4 *= beta */

    /* Inner loop over k */
    movq    %rbp, %r10                /* R10 = B_row = base_B */
    xorq    %rdx, %rdx                /* RDX = k = 0 */
.loop_k_vec:
    cmpq    %r14, %rdx
    jge     .done_k_vec

    /* Broadcast A[i,k] to all lanes of YMM2 */
    vbroadcastsd (%rdi,%rdx,8), %ymm2 /* YMM2 = A[i,k] */

    /* YMM2 = alpha * A[i,k] */
    vmulpd  %ymm0, %ymm2, %ymm2       /* YMM2 *= alpha */

    /* Load B[k, j_chunk] */
    vmovupd (%r10,%rcx,8), %ymm3      /* YMM3 = B[k, j_chunk..j_chunk+3] */

    /* Multiply and accumulate: YMM4 += YMM2 * YMM3 */
    vmulpd  %ymm2, %ymm3, %ymm5       /* YMM5 = alpha*A[i,k] * B[k, j_chunk] */
    vaddpd  %ymm5, %ymm4, %ymm4       /* YMM4 += YMM5 */

    /* Next k */
    addq    %r9, %r10                 /* B_row += ldb */
    incq    %rdx
    jmp     .loop_k_vec
.done_k_vec:

    /* Store updated C[i, j_chunk] */
    vmovupd %ymm4, (%rsi,%rcx,8)

    /* Next j_chunk (step 4) */
    addq    $4, %rcx
    jmp     .loop_j_vec

    /* Remainder loop for nj % 4 != 0 (scalar) */
.loop_j_scalar:
    cmpq    %r13, %rcx
    jge     .done_j_scalar

    /* Load C[i, j] */
    movsd   (%rsi,%rcx,8), %xmm4      /* XMM4 = C[i, j] */

    /* Scale by beta */
    mulsd   %xmm1, %xmm4              /* XMM4 *= beta */

    /* Inner loop over k (scalar) */
    movq    %rbp, %r10                /* R10 = B_row = base_B */
    xorq    %rdx, %rdx                /* RDX = k = 0 */
.loop_k_scalar:
    cmpq    %r14, %rdx
    jge     .done_k_scalar

    /* Load A[i,k] */
    movsd   (%rdi,%rdx,8), %xmm2      /* XMM2 = A[i,k] */
    mulsd   %xmm0, %xmm2              /* XMM2 = alpha * A[i,k] */

    /* Load B[k, j] */
    movsd   (%r10,%rcx,8), %xmm3      /* XMM3 = B[k, j] */
    mulsd   %xmm2, %xmm3              /* XMM3 *= alpha * A[i,k] */
    addsd   %xmm3, %xmm4              /* XMM4 += XMM3 */

    /* Next k */
    addq    %r9, %r10                 /* B_row += ldb */
    incq    %rdx
    jmp     .loop_k_scalar
.done_k_scalar:

    /* Store C[i, j] */
    movsd   %xmm4, (%rsi,%rcx,8)

    /* Next j */
    incq    %rcx
    jmp     .loop_j_scalar
.done_j_scalar:

    /* Advance to next row i */
    addq    %r9, %rsi                 /* C_row += ldc */
    addq    %r8, %rdi                 /* A_row += lda */
    incq    %rax
    jmp     .loop_i
.done_i:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
