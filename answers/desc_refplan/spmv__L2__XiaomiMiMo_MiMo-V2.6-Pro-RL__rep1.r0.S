/* spmv: y = M*x for sparse M in CSR format.
 *
 * System V ABI arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,  r9  = x,      8(%rsp) = y   (7th argument, on the stack)
 *
 * On entry %rsp points at the return address, so the first stack argument
 * (y) is at 8(%rsp).  The function is a leaf, %rsp is never changed, so the
 * offset stays valid for the whole call.
 *
 * Registers used (all caller-saved, nothing saved/restored):
 *   rdi  = rows remaining
 *   rdx  = &rowptr[i]        (advances by 8 per row)
 *   r10  = &y[i]             (advances by 8 per row)
 *   rax  = k, current nonzero position
 *   rsi  = k_end = rowptr[i+1]   (ncols is not needed any more)
 *   r11  = col[k]
 *   xmm0 = running row sum, xmm1 = scratch
 *
 * The accumulation order is exactly k = rowptr[i] .. rowptr[i+1]-1,
 * i.e. same as a naive sequential loop.  Any row (including empty ones)
 * is always written to y.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           /* r10 = y */

.Lrow:                                  /* for i = 0 .. nrows-1 */
        movq    (%rdx), %rax            /* k     = rowptr[i]   */
        movq    8(%rdx), %rsi           /* k_end = rowptr[i+1] */
        xorpd   %xmm0, %xmm0            /* sum = 0.0           */

        cmpq    %rsi, %rax
        jge     .Lstore                 /* empty row -> just store 0.0 */

.Lnnz:                                  /* for k < k_end */
        movq    (%rcx,%rax,8), %r11     /* r11  = col[k]           */
        movsd   (%r8,%rax,8), %xmm1     /* xmm1 = val[k]           */
        mulsd   (%r9,%r11,8), %xmm1     /* xmm1 = val[k] * x[col[k]] */
        addsd   %xmm1, %xmm0            /* sum  += ...             */
        incq    %rax                    /* k++                     */
        cmpq    %rsi, %rax
        jl      .Lnnz

.Lstore:
        movsd   %xmm0, (%r10)           /* y[i] = sum */
        addq    $8, %rdx                /* &rowptr[i+1] */
        addq    $8, %r10                /* &y[i+1]      */
        decq    %rdi
        jg      .Lrow

        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
