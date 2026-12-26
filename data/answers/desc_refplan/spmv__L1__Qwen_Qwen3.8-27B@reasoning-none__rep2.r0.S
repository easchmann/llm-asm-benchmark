/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * x86-64 System V:
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    /*
     * Save the y pointer (7th argument) from the stack.
     * We need to preserve the argument registers since we'll use them.
     * Actually, let's think about register allocation more carefully.
     *
     * On entry:
     *   rdi = nrows
     *   rsi = ncols (not really needed except for bounds, but we can ignore)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   8(%rsp) = y
     *
     * Let's use:
     *   rdi = remaining rows (initially nrows)
     *   rdx = rowptr pointer, advances by 8 each row
     *   r10 = y pointer, advances by 8 each row
     *
     * For inner loop:
     *   r11 = k (current position in col/val arrays)
     *   r12 = end (rowptr[i+1])
     *   r13 = col array pointer (constant, = rcx)
     *   r14 = val array pointer (constant, = r8)
     *   r15 = x array pointer (constant, = r9)
     *
     * Actually, let me reconsider. The plan says:
     * - rdi counts remaining rows
     * - rdx advances by 8 bytes per row (points at rowptr[i])
     * - r10 by 8 bytes per row (points at y[i])
     * - rax is k
     * - rsi holds end position
     * - r11 holds col[k]
     * - xmm0 is row sum
     * - xmm1 temporary
     *
     * But wait, rsi is ncols on entry. We need to be careful.
     * Let me just save what we need.
     *
     * Actually, the simplest approach:
     * - Load y into a register
     * - Keep rowptr, col, val, x in registers
     * - Use rdi as row counter
     *
     * Let's use:
     *   rdi = nrows (remaining rows)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   r10 = y
     *
     * For the outer loop, we need:
     *   - current row's start: (long)*rowptr
     *   - current row's end: (long)*(rowptr+1)
     *
     * Let me just use a clean implementation:
     */

    movq    8(%rsp), %r10       /* r10 = y */

    /* 
     * We need to be careful with rsi (ncols). 
     * Let's save ncols somewhere if needed, but actually we don't 
     * strictly need ncols for this computation since we're just 
     * summing val[k]*x[col[k]] for each row.
     *
     * Actually, we don't need ncols at all! The CSR format tells us
     * exactly which elements to use. Let me proceed without it.
     *
     * Wait, I do need to think about this more carefully. Let me 
     * use a straightforward implementation.
     */

    /* 
     * Register plan:
     *   rdi = nrows (loop counter, decremented)
     *   rdx = rowptr (advances)
     *   rcx = col (constant)
     *   r8  = val (constant)
     *   r9  = x (constant)
     *   r10 = y (advances)
     *
     * Inner loop registers:
     *   rax = k (current index)
     *   rbx = end (rowptr[i+1])
     *   xmm0 = sum
     *   xmm1 = temp for x[col[k]]
     */

.Louter:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax         /* rax = k = rowptr[i] */
    movq    8(%rdx), %rbx        /* rbx = end = rowptr[i+1] */

    /* Initialize sum to 0.0 */
    xorps   %xmm0, %xmm0

    /* Inner loop: for k = rax to rbx-1 */
.Linner:
    cmpq    %rax, %rbx
    jge     .Lrowdone

    /* Load col[k] */
    movq    (%rcx,%rax,8), %r11  /* r11 = col[k] */

    /* Load x[col[k]] into xmm1 */
    movsd   (%r9,%r11,8), %xmm1

    /* Load val[k] into xmm2 (use xmm2 as temp, or multiply) */
    movsd   (%r8,%rax,8), %xmm2

    /* sum += val[k] * x[col[k]] */
    mulsd   %xmm1, %xmm2         /* xmm2 = val[k] * x[col[k]] */
    addsd   %xmm2, %xmm0         /* xmm0 = sum */

    /* Increment k */
    incq    %rax

    jmp     .Linner

.Lrowdone:
    /* Store y[i] = sum */
    movsd   %xmm0, (%r10)

    /* Advance pointers and decrement row counter */
    addq    $8, %rdx             /* rowptr += 1 */
    addq    $8, %r10             /* y += 1 */
    decq    %rdi

    jmp     .Louter

.Ldone:
    ret

    .size spmv, .-spmv
