/* Sparse matrix-vector multiplication (SpMV) in CSR format.
 * y = M * x
 * Arguments (System V AMD64 ABI):
 *   RDI = nrows (long)
 *   RSI = ncols (long)
 *   RDX = rowptr (const long*)
 *   RCX = col    (const long*)
 *   R8  = val    (const double*)
 *   R9  = x      (const double*)
 *   [RSP+8] = y  (double*)  // 7th argument on stack
 *
 * Uses AVX scalar instructions (VEX-encoded). No AVX-512.
 * Callee-saved register RBX is used for row index and saved/restored.
 */

.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Save callee-saved RBX (used as row index) */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    /* Load y pointer from stack (7th argument).
     * Stack layout after push %rbx:
     *   0(%rsp)  = saved RBX
     *   8(%rsp)  = return address
     *   16(%rsp) = y
     */
    movq    16(%rsp), %r10        /* %r10 = y */

    /* Initialize row index i = 0 in %rbx */
    xorq    %rbx, %rbx

.row_loop:
    /* Loop over rows: for (i = 0; i < nrows; ++i) */
    cmpq    %rdi, %rbx            /* compare i (rbx) with nrows (rdi) */
    jge     .done                 /* if i >= nrows, exit */

    /* row_start = rowptr[i], row_end = rowptr[i+1] */
    movq    (%rdx,%rbx,8), %rax   /* %rax = rowptr[i] */
    movq    8(%rdx,%rbx,8), %rsi  /* %rsi = rowptr[i+1] */

    /* Initialize sum = 0.0 in %xmm0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Check for empty row */
    cmpq    %rsi, %rax
    je      .store_zero

.inner_loop:
    /* Load column index: col[row_start] */
    movq    (%rcx,%rax,8), %r11   /* %r11 = column index */

    /* Load matrix value: val[row_start] */
    vmovsd  (%r8,%rax,8), %xmm1   /* %xmm1 = val[row_start] */

    /* Load vector element: x[column] */
    vmovsd  (%r9,%r11,8), %xmm2   /* %xmm2 = x[column] */

    /* Multiply and accumulate: sum += val * x */
    vmulsd  %xmm2, %xmm1, %xmm1   /* %xmm1 = val * x */
    vaddsd  %xmm1, %xmm0, %xmm0   /* %xmm0 += %xmm1 */

    /* Next nonzero */
    incq    %rax
    cmpq    %rsi, %rax
    jne     .inner_loop

.store_result:
    /* Store sum into y[i] */
    vmovsd  %xmm0, (%r10,%rbx,8)
    incq    %rbx
    jmp     .row_loop

.store_zero:
    /* Store 0.0 for empty row */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)
    incq    %rbx
    jmp     .row_loop

.done:
    /* Restore RBX and return */
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret

.size spmv, .-spmv
