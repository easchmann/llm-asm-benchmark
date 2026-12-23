/* spmv.S - sparse matrix (CSR) times dense vector, y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     stack 8(%rsp) = y
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push %rbx
    mov 16(%rsp), %rbx          /* rbx = y */

    /* Loop over rows:
     *   rdi = remaining row count
     *   rdx = rowptr cursor
     *   rbx = y cursor
     *   rsi = start offset (bytes) into col/val for current row
     *   r11 = end offset (bytes) into col/val for current row
     *   r10 = running offset (bytes) into col/val
     *   rax = current column index
     *   xmm0 = row accumulator, xmm1 = product temp
     */
.Lrowloop:
    mov (%rdx), %rsi            /* start = rowptr[i]      */
    mov 8(%rdx), %r11           /* end   = rowptr[i+1]    */
    shl $3, %rsi                /* byte offset of start   */
    shl $3, %r11                /* byte offset of end     */
    mov %rsi, %r10              /* k = start              */
    xorpd %xmm0, %xmm0          /* acc = 0.0              */
    cmp %r11, %r10
    jae .Lstore                 /* empty row -> store 0   */

.Linloop:
    mov (%rcx,%r10), %rax       /* c = col[k]             */
    movsd (%r9,%rax,8), %xmm1   /* tmp = x[c]             */
    mulsd (%r8,%r10), %xmm1     /* tmp *= val[k]          */
    addsd %xmm1, %xmm0          /* acc += tmp             */
    add $8, %r10
    cmp %r11, %r10
    jb .Linloop

.Lstore:
    movsd %xmm0, (%rbx)         /* y[i] = acc             */
    add $8, %rbx
    add $8, %rdx
    dec %rdi
    jne .Lrowloop

    pop %rbx
    ret

    .size spmv, . - spmv
