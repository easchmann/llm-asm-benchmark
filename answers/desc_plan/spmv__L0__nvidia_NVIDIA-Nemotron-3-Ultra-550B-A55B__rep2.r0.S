/* spmv.S - Sparse matrix-vector multiplication (CSR format)
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Implements: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * x86-64, AT&T syntax, System V ABI, AVX (scalar double-precision).
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .align  16
spmv:
    /* ---- Prologue --------------------------------------------------- */
    /* 7th integer argument (y) is at 8(%rsp) on entry. Load it now. */
    mov     8(%rsp), %r11          # %r11 = y (output array)
    push    %r12                   # save callee-saved %r12 (used for col[k])

    /* ---- Register map ------------------------------------------------
     * %rdi  = nrows  (unchanged, loop bound)
     * %rsi  = ncols  (unused, free to clobber)
     * %rdx  = rowptr (base)
     * %rcx  = col    (base)
     * %r8   = val    (base)
     * %r9   = x      (base)
     * %r10  = i      (outer loop index, 0 .. nrows-1)
     * %r11  = y      (base, loaded above)
     * %r12  = col[k] (temporary, callee-saved)
     * %rax  = k      (inner loop index)
     * %xmm0 = accumulator s
     * %xmm1 = val[k]
     * %xmm2 = x[col[k]]
     */

    /* ---- Outer loop over rows --------------------------------------- */
    xor     %r10, %r10              # i = 0
    .align  16
.Louter_loop:
    cmp     %rdi, %r10              # compare i with nrows
    jge     .Ldone                  # if i >= nrows, exit

    /* Load rowptr[i]   -> start index (k) */
    mov     (%rdx,%r10,8), %rax
    /* Load rowptr[i+1] -> end index   */
    mov     8(%rdx,%r10,8), %rsi

    /* Initialize accumulator s = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Check for empty row */
    cmp     %rsi, %rax
    jge     .Lstore_result          # if start >= end, skip inner loop

    /* ---- Inner loop over non-zeros in row i ------------------------ */
    .align  16
.Linner_loop:
    /* Load column index col[k] */
    mov     (%rcx,%rax,8), %r12

    /* Load val[k] */
    vmovsd  (%r8,%rax,8), %xmm1

    /* Load x[col[k]] */
    vmovsd  (%r9,%r12,8), %xmm2

    /* Multiply: val[k] * x[col[k]] */
    vmulsd  %xmm2, %xmm1, %xmm1

    /* Accumulate: s += product */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Increment k and loop */
    inc     %rax
    cmp     %rsi, %rax
    jl      .Linner_loop

    /* ---- Store result ----------------------------------------------- */
.Lstore_result:
    vmovsd  %xmm0, (%r11,%r10,8)   # y[i] = s

    /* Next row */
    inc     %r10
    jmp     .Louter_loop

.Ldone:
    /* ---- Epilogue --------------------------------------------------- */
    pop     %r12                   # restore %r12
    ret

    .size   spmv, .-spmv
