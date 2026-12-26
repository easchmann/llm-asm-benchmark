/* spmv.s - Sparse matrix-vector multiplication (CSR) using scalar SSE2
 *
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

.section .text
.global spmv
.type spmv, @function

spmv:
    /* ------------------------------------------------------------
     * Prologue: load arguments into working registers
     * ------------------------------------------------------------ */
    mov     8(%rsp), %r10          # y (7th argument on stack)
    mov     %rdx, %r11             # r11 = rowptr base
    test    %rdi, %rdi             # nrows
    jz      .Lreturn               # (spec guarantees nrows>=1, but be safe)

    /* ------------------------------------------------------------
     * Outer loop over rows
     * ------------------------------------------------------------ */
.Louter_loop:
    mov     (%r11), %rdx           # row_start = rowptr[i]
    mov     8(%r11), %rsi          # row_end   = rowptr[i+1]
    add     $8, %r11               # advance rowptr pointer for next iteration

    /* Initialize scalar accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0    # xmm0 = 0.0

    /* ------------------------------------------------------------
     * Scalar inner loop over nonzeros in current row
     * ------------------------------------------------------------ */
.Linner_loop:
    cmp     %rdx, %rsi             # compare k (rdx) with row_end (rsi)
    jle     .Lstore_result         # if k >= row_end, done with row

    mov     (%rcx, %rdx, 8), %rax  # rax = col[k]
    vmovsd  (%r9, %rax, 8), %xmm1  # xmm1 = x[col[k]]
    vmovsd  (%r8, %rdx, 8), %xmm2  # xmm2 = val[k]
    vmulsd  %xmm2, %xmm1, %xmm1    # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

    inc     %rdx                   # k++
    jmp     .Linner_loop

    /* ------------------------------------------------------------
     * Store result and advance to next row
     * ------------------------------------------------------------ */
.Lstore_result:
    vmovsd  %xmm0, (%r10)          # y[i] = sum
    add     $8, %r10               # advance y pointer

    dec     %rdi                   # nrows--
    jnz     .Louter_loop

.Lreturn:
    ret

.size spmv, .-spmv
