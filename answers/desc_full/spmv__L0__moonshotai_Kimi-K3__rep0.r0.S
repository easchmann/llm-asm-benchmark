/* spmv.S — sparse matrix-vector product for CSR matrices
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument mapping:
 *   rdi = nrows
 *   rsi = ncols          (not needed by the algorithm)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) at entry = y (7th argument, passed on the stack)
 *
 * Only SSE2 scalar floating point is used (an allowed subset).
 * No other functions are called.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10         /* r10 = y (stack argument)      */
    testq   %rdi, %rdi
    jle     .Lret                 /* guard; spec says nrows >= 1   */

    pushq   %rbx
    pushq   %r12

    movq    (%rdx), %rax          /* k   = rowptr[0]               */
    xorl    %r11d, %r11d          /* i   = 0                       */

.Lrow:
    movq    8(%rdx,%r11,8), %rbx  /* end = rowptr[i+1]             */
    movq    %rbx, %rsi
    subq    %rax, %rsi            /* count = end - k (>= 0)        */

    xorpd   %xmm0, %xmm0          /* s0 = 0.0                      */
    xorpd   %xmm2, %xmm2          /* s1 = 0.0 (2nd accumulator)    */

    cmpq    $2, %rsi
    jl      .Ltail

.Lpair:                           /* two nonzeros per iteration    */
    movq    (%rcx,%rax,8), %r12   /* col[k]                        */
    movsd   (%r8,%rax,8), %xmm1   /* val[k]                        */
    mulsd   (%r9,%r12,8), %xmm1   /* val[k] * x[col[k]]            */
    addsd   %xmm1, %xmm0          /* s0 += ...                     */

    movq    8(%rcx,%rax,8), %r12  /* col[k+1]                      */
    movsd   8(%r8,%rax,8), %xmm3  /* val[k+1]                      */
    mulsd   (%r9,%r12,8), %xmm3   /* val[k+1] * x[col[k+1]]        */
    addsd   %xmm3, %xmm2          /* s1 += ...                     */

    addq    $2, %rax
    subq    $2, %rsi
    cmpq    $2, %rsi
    jge     .Lpair

.Ltail:                           /* at most one nonzero left      */
    testq   %rsi, %rsi
    jle     .Lstore
    movq    (%rcx,%rax,8), %r12
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%r12,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax

.Lstore:
    addsd   %xmm2, %xmm0          /* merge the two partial sums    */
    movsd   %xmm0, (%r10,%r11,8)  /* y[i] = s                      */
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    popq    %r12
    popq    %rbx
.Lret:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
