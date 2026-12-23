/*
 * atax - Matrix transpose-vector multiplication: y = A^T * (A * x)
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX2 (256-bit YMM registers).
 */

#include <linux/unistd.h>   /* for .section, .text, etc. */

.section .text
.balign 32
.globl atax
.type atax, @function

atax:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (callee-saved):
     *   rbx  = y  (output vector base)
     *   rbp  = tmp (intermediate vector base)
     *   r12  = m  (rows)
     *   r13  = n  (columns)
     *   r14  = A  (matrix base)
     *   r15  = x  (input vector base)
     * ---------------------------------------------------------- */
    movq    %rdi, %r12        /* m  */
    movq    %rsi, %r13        /* n  */
    movq    %rdx, %r14        /* A  */
    movq    %rcx, %r15        /* x  */
    movq    %r8,  %rbx        /* y  */
    movq    %r9,  %rbp        /* tmp */

    /* ------------------------------------------------------------
     * Pre-compute constants
     *   r10 = row_stride = n * 8 (bytes)
     *   r11 = n_vec = n rounded down to multiple of 4
     * ---------------------------------------------------------- */
    leaq    (%r13,%r13,1), %r10       /* r10 = 2*n */
    shlq    $2, %r10                  /* r10 = 8*n = row_stride in bytes */

    movq    %r13, %r11
    andq    $-4, %r11                 /* r11 = n & ~3 (multiple of 4) */

    /* ------------------------------------------------------------
     * Zero the output vector y (n elements)
     * Use vector stores for the bulk, scalar for remainder.
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 */
    xorq    %rcx, %rcx                /* rcx = element index j */

.Lzero_vec:
    cmpq    %r11, %rcx
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rbx,%rcx,8)      /* store 4 doubles */
    addq    $4, %rcx
    jmp     .Lzero_vec

.Lzero_scalar:
    cmpq    %r13, %rcx
    jae     .Lfirst_loop
    movq    $0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Lzero_scalar

    /* ------------------------------------------------------------
     * First loop: tmp = A * x
     * Outer loop over rows i = 0 .. m-1
     *   tmp[i] = sum_j A[i*n + j] * x[j]
     * ---------------------------------------------------------- */
.Lfirst_loop:
    /* rax = i (row index) */
    xorq    %rax, %rax
    movq    %r14, %rsi                /* rsi = row_ptr = A */

.Louter1:
    cmpq    %r12, %rax
    jae     .Lsecond_loop

    vxorpd  %ymm1, %ymm1, %ymm1       /* ymm1 = vector accumulator */
    xorq    %rcx, %rcx                /* rcx = j (element index) */

.Linner1_vec:
    cmpq    %r11, %rcx
    jae     .Linner1_hadd

    vmovupd (%rsi,%rcx,8), %ymm2      /* load A[i, j:j+3] */
    vmovupd (%r15,%rcx,8), %ymm3      /* load x[j:j+3]    */
    vmulpd  %ymm3, %ymm2, %ymm2       /* ymm2 = A * x     */
    vaddpd  %ymm2, %ymm1, %ymm1       /* accumulate       */
    addq    $4, %rcx
    jmp     .Linner1_vec

.Linner1_hadd:
    /* Horizontal reduction of ymm1 (4 doubles) -> scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2     /* high 128 bits -> xmm2 */
    vaddpd  %xmm2, %xmm1, %xmm1       /* add low + high   */
    vhaddpd %xmm1, %xmm1, %xmm1       /* hadd -> xmm1[0] = sum */
    /* xmm1 now holds the vector sum in its low 64 bits */

    /* Scalar remainder loop for j = n_vec .. n-1 */
.Linner1_scalar:
    cmpq    %r13, %rcx
    jae     .Lstore_tmp
    vmovsd  (%rsi,%rcx,8), %xmm2      /* A[i, rcx] */
    vmulsd  (%r15,%rcx,8), %xmm2, %xmm2 /* A * x */
    vaddsd  %xmm2, %xmm1, %xmm1       /* accumulate */
    incq    %rcx
    jmp     .Linner1_scalar

.Lstore_tmp:
    vmovsd  %xmm1, (%rbp,%rax,8)      /* tmp[i] = sum */
    incq    %rax
    addq    %r10, %rsi                /* row_ptr += row_stride */
    jmp     .Louter1

    /* ------------------------------------------------------------
     * Second loop: y = A^T * tmp
     * Outer loop over rows i = 0 .. m-1
     *   for j = 0 .. n-1: y[j] += A[i*n + j] * tmp[i]
     * ---------------------------------------------------------- */
.Lsecond_loop:
    xorq    %rax, %rax                /* rax = i */
    movq    %r14, %rsi                /* rsi = row_ptr = A */

.Louter2:
    cmpq    %r12, %rax
    jae     .Ldone

    /* Broadcast tmp[i] to all lanes of ymm6 */
    vbroadcastsd (%rbp,%rax,8), %ymm6
    xorq    %rcx, %rcx                /* rcx = j */

.Linner2_vec:
    cmpq    %r11, %rcx
    jae     .Linner2_scalar

    vmovupd (%rbx,%rcx,8), %ymm4      /* load y[j:j+3]   */
    vmovupd (%rsi,%rcx,8), %ymm5      /* load A[i,j:j+3] */
    vmulpd  %ymm6, %ymm5, %ymm5       /* ymm5 *= tmp[i]  */
    vaddpd  %ymm5, %ymm4, %ymm4       /* ymm4 += ymm5    */
    vmovupd %ymm4, (%rbx,%rcx,8)      /* store y[j:j+3]  */
    addq    $4, %rcx
    jmp     .Linner2_vec

.Linner2_scalar:
    cmpq    %r13, %rcx
    jae     .Lnext_row2

    /* Scalar: y[rcx] += A[i,rcx] * tmp[i] */
    vmovsd  (%rbx,%rcx,8), %xmm4      /* y[rcx] */
    vmulsd  (%rsi,%rcx,8), %ymm6, %xmm5 /* A[i,rcx] * tmp[i] (ymm6[0]) */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Linner2_scalar

.Lnext_row2:
    incq    %rax
    addq    %r10, %rsi                /* next row */
    jmp     .Louter2

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ---------------------------------------------------------- */
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
