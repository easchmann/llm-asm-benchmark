/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x,
 *           double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col,
 *   %r8  = val,   %r9  = x,     8(%rsp) = y  (7th argument)
 *
 * CSR layout: rowptr has nrows+1 entries; the non-zeros of row i occupy
 * positions rowptr[i] .. rowptr[i+1]-1 of col and val.  Rows may be empty.
 *
 * Computes y = M*x, i.e.  y[i] = sum_k val[k] * x[col[k]]
 *                  for k = rowptr[i] .. rowptr[i+1]-1.
 * The terms of each row are summed in their natural order, exactly like
 * a straightforward scalar reference implementation.
 *
 * Registers
 *   %rdi = number of rows left
 *   %rdx = pointer to rowptr[i]          (advances by 8 per row)
 *   %rsi = p_end   (rowptr[i+1])
 *   %rax = p       (index into col/val)
 *   %r10 = column index of the current entry
 *   %r11 = pointer to y[i]               (advances by 8 per row)
 *   %xmm0 = running sum, %xmm1 = current term
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11           /* y */
        testq   %rdi, %rdi
        jle     .Ldone                  /* nrows >= 1 is guaranteed */

        .p2align 4
.Lrow:
        movq    (%rdx), %rax            /* p     = rowptr[i]    */
        movq    8(%rdx), %rsi           /* p_end = rowptr[i+1]  */
        addq    $8, %rdx

        xorpd   %xmm0, %xmm0            /* sum = 0.0 */
        cmpq    %rsi, %rax
        jge     .Lstore                 /* empty row -> 0.0 */

.Lnz:
        movq    (%rcx,%rax,8), %r10     /* c = col[p]               */
        movq    (%r8,%rax,8), %xmm1     /* v = val[p]               */
        mulsd   (%r9,%r10,8), %xmm1     /* t = v * x[c]             */
        addsd   %xmm1, %xmm0            /* sum += t                 */
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lnz

.Lstore:
        movsd   %xmm0, (%r11)           /* y[i] = sum               */
        addq    $8, %r11
        decq    %rdi
        jg      .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
