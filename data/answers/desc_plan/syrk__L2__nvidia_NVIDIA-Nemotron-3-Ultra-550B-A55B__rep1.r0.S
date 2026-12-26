/* syrk.S - SYRK: symmetric rank-k update (lower triangle)
 * C = alpha * A * A^T + beta * C
 * Only the lower triangle of C (j <= i) is updated.
 *
 * x86-64, AT&T syntax, GNU assembler, System V AMD64 ABI
 * Uses SSE2, AVX, AVX2 (no AVX-512)
 */

#include <linux/version.h>
#include <asm/unistd.h>

.section .text
.global syrk
.type syrk, @function

syrk:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ----------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* -------------------------------------------------------------
     * Argument copy and constant setup
     *   RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta,
     *   RDX = C, RCX = A
     * ----------------------------------------------------------- */
    movq    %rdi, %r12          /* R12 = n */
    movq    %rsi, %r13          /* R13 = m */
    movq    %rdx, %r14          /* R14 = C (base) */
    movq    %rcx, %r15          /* R15 = A (base) */

    /* stride_C = n * 8 (bytes per row of C) */
    leaq    (%r12,%r12,4), %r10 /* R10 = n*5 */
    shlq    $1, %r10            /* R10 = n*10? Wait, we need n*8. */
    /* Better: multiply n by 8 */
    movq    %r12, %r10
    shlq    $3, %r10            /* R10 = n * 8 (stride_C) */

    /* stride_A = m * 8 (bytes per row of A) */
    movq    %r13, %r11
    shlq    $3, %r11            /* R11 = m * 8 (stride_A) */

    /* vector_limit_m = m & ~3 (largest multiple of 4 <= m) */
    movq    %r13, %r9
    andq    $-4, %r9            /* R9 = vector_limit_m */

    /* rowC_i = C (start of current row of C) */
    movq    %r14, %rdi          /* RDI = rowC_i */
    /* rowA_i = A (start of current row of A) */
    movq    %r15, %rsi          /* RSI = rowA_i */

    /* outer loop index i = 0 */
    xorq    %rbx, %rbx          /* RBX = i */

.L_outer_loop:
    cmpq    %r12, %rbx          /* compare i with n */
    jge     .L_outer_done       /* if i >= n, exit outer loop */

    /* middle loop index j = 0 */
    xorq    %rbp, %rbp          /* RBP = j */
    /* rowA_j = A (start of row 0 of A) */
    movq    %r15, %rdx          /* RDX = rowA_j */
    /* ptr_Cij = rowC_i (points to C[i][0]) */
    movq    %rdi, %rcx          /* RCX = ptr_Cij */

.L_middle_loop:
    cmpq    %rbx, %rbp          /* compare j with i */
    jg      .L_middle_done      /* if j > i, exit middle loop */

    /* -----------------------------------------------------------
     * Compute dot product of row i and row j of A (length m)
     * Vector accumulator in YMM2 (4 partial sums)
     * ---------------------------------------------------------- */
    vxorpd  %ymm2, %ymm2, %ymm2     /* zero YMM2 */
    xorq    %r8, %r8                /* R8 = k = 0 */

    /* Vector loop: process 4 doubles per iteration */
    cmpq    %r9, %r8                /* compare k with vector_limit_m */
    jge     .L_vector_done          /* if k >= vector_limit_m, skip vector loop */

.L_vector_loop:
    vmovupd (%rsi,%r8,8), %ymm0     /* load A[i][k..k+3] */
    vmovupd (%rdx,%r8,8), %ymm1     /* load A[j][k..k+3] */
    vmulpd  %ymm1, %ymm0, %ymm0     /* element-wise multiply */
    vaddpd  %ymm0, %ymm2, %ymm2     /* accumulate */
    addq    $4, %r8                 /* k += 4 */
    cmpq    %r9, %r8
    jl      .L_vector_loop

.L_vector_done:
    /* Horizontal reduction of YMM2 to scalar in XMM2 */
    vextractf128 $1, %ymm2, %xmm3   /* high 128 bits -> XMM3 */
    vaddpd  %xmm3, %xmm2, %xmm2     /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2     /* horizontal add: xmm2[0] += xmm2[1] */

    /* Scalar remainder loop for k = vector_limit_m .. m-1 */
    cmpq    %r13, %r8               /* compare k with m */
    jge     .L_scalar_done

.L_scalar_loop:
    movsd   (%rsi,%r8,8), %xmm3     /* load A[i][k] */
    mulsd   (%rdx,%r8,8), %xmm3     /* multiply by A[j][k] */
    addsd   %xmm3, %xmm2            /* accumulate into scalar sum (low 64 bits of XMM2) */
    incq    %r8
    cmpq    %r13, %r8
    jl      .L_scalar_loop

.L_scalar_done:
    /* -----------------------------------------------------------
     * Update C[i][j] = alpha * dot + beta * C[i][j]
     * dot product is in XMM2 (low 64 bits)
     * alpha in XMM0, beta in XMM1
     * ---------------------------------------------------------- */
    mulsd   %xmm0, %xmm2            /* alpha * dot */
    movsd   (%rcx), %xmm3           /* load old C[i][j] */
    mulsd   %xmm1, %xmm3            /* beta * old */
    addsd   %xmm3, %xmm2            /* alpha*dot + beta*old */
    movsd   %xmm2, (%rcx)           /* store result */

    /* -----------------------------------------------------------
     * Increment middle loop: j++, rowA_j += stride_A, ptr_Cij += 8
     * ---------------------------------------------------------- */
    incq    %rbp
    addq    %r11, %rdx              /* rowA_j += stride_A */
    addq    $8, %rcx                /* ptr_Cij += sizeof(double) */
    jmp     .L_middle_loop

.L_middle_done:
    /* -----------------------------------------------------------
     * Increment outer loop: i++, rowC_i += stride_C, rowA_i += stride_A
     * ---------------------------------------------------------- */
    incq    %rbx
    addq    %r10, %rdi              /* rowC_i += stride_C */
    addq    %r11, %rsi              /* rowA_i += stride_A */
    jmp     .L_outer_loop

.L_outer_done:
    /* -------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ----------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
