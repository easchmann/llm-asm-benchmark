/*  Sparse matrix-vector multiplication (CSR format) using AVX2
 *  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y);
 */
#include <linux/errno.h>

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = nrows
     *   rsi = ncols (unused in computation)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   y   = 16(%rbp)   (7th argument on stack)
     */
    movq    16(%rbp), %r10        # y pointer
    movq    %rdi, %r11            # nrows (loop bound)
    xorq    %rbx, %rbx            # row index i = 0

    /* Main loop over rows */
.row_loop:
    cmpq    %r11, %rbx
    jge     .done

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %rbx, 8), %r12     # start = rowptr[i]
    movq    8(%rdx, %rbx, 8), %r13    # end   = rowptr[i+1]

    /* If row is empty, store 0.0 and continue */
    cmpq    %r12, %r13
    je      .row_zero

    /* Initialize accumulator (YMM0 = 0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Set up vectorized loop: process 4 nonzeros per iteration */
    movq    %r12, %r14                # current index k = start
    movq    %r13, %r15                # end index
    subq    %r14, %r15                # remaining count
    shrq    $2, %r15                  # number of 4-element chunks
    testq   %r15, %r15
    jz      .remainder_loop

.vector_loop:
    /* Load 4 values from val (contiguous) */
    vmovupd (%r8, %r14, 8), %ymm1     # val[k..k+3]

    /* Load 4 column indices */
    movq    (%rcx, %r14, 8), %rax     # col[k]
    movq    8(%rcx, %r14, 8), %rdi    # col[k+1]
    movq    16(%rcx, %r14, 8), %rsi   # col[k+2]
    movq    24(%rcx, %r14, 8), %rdx   # col[k+3]

    /* Gather x[col[...]] into YMM2 */
    vmovsd  (%r9, %rax, 8), %xmm2     # x[col[k]]
    vmovsd  (%r9, %rdi, 8), %xmm3     # x[col[k+1]]
    vmovsd  (%r9, %rsi, 8), %xmm4     # x[col[k+2]]
    vmovsd  (%r9, %rdx, 8), %xmm5     # x[col[k+3]]

    /* Combine into two XMM registers (2 doubles each) */
    vunpcklpd %xmm3, %xmm2, %xmm2     # xmm2 = [x[col[k]], x[col[k+1]]]
    vunpcklpd %xmm5, %xmm4, %xmm4     # xmm4 = [x[col[k+2]], x[col[k+3]]]

    /* Merge into one YMM register (4 doubles) */
    vinsertf128 $1, %xmm4, %ymm2, %ymm2   # ymm2 = [x[col[k]], x[col[k+1]], x[col[k+2]], x[col[k+3]]]

    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Next chunk */
    addq    $4, %r14
    decq    %r15
    jnz     .vector_loop

.remainder_loop:
    /* Process remaining 1-3 elements */
    cmpq    %r13, %r14
    jge     .horizontal_sum

    /* Scalar loop for remainder */
    vmovsd  (%r8, %r14, 8), %xmm1         # val[k]
    movq    (%rcx, %r14, 8), %rax         # col[k]
    vmovsd  (%r9, %rax, 8), %xmm2         # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0           # accumulate into low 64 bits of ymm0
    incq    %r14
    jmp     .remainder_loop

.horizontal_sum:
    /* Horizontal sum of YMM0 (4 doubles) -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0           # add high to low (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add -> both 64-bit lanes hold sum

    /* Store result y[i] */
    vmovsd  %xmm0, (%r10, %rbx, 8)

.next_row:
    incq    %rbx
    jmp     .row_loop

.row_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %rbx, 8)
    jmp     .next_row

.done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
