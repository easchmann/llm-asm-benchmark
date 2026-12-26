/* spmv: CSR sparse matrix-vector multiplication.
   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
   System V AMD64 calling convention, AT&T syntax. */

    .globl spmv
    .text

spmv:
    /* Load the 7th argument (y) from the stack before we push. */
    movq    8(%rsp), %r10          /* r10 = y */

    /* Save callee-saved registers we will use. */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to chosen callee-saved registers. */
    movq    %rdi, %r11             /* r11 = nrows */
    movq    %rdx, %r13             /* r13 = rowptr */
    movq    %rcx, %r14             /* r14 = col   */
    movq    %r8,  %r15             /* r15 = val   */
    movq    %r9,  %rbx             /* rbx = x     */
    movq    %r10, %r12             /* r12 = y     */

    /* Initialize row index i = 0 (use %rbp). */
    xorl    %ebp, %ebp             /* i = 0 */

.Louter:
    /* Check if all rows processed. */
    cmpq    %r11, %rbp
    jge     .Ldone

    /* Load start = rowptr[i] and end = rowptr[i+1]. */
    movq    (%r13,%rbp,8), %rax    /* rax = rowptr[i]   */
    movq    8(%r13,%rbp,8), %rcx   /* rcx = rowptr[i+1] */

    /* Initialize sum = 0.0 in %xmm0. */
    pxor    %xmm0, %xmm0

    /* If start >= end, row is empty -> store 0.0 */
    cmpq    %rax, %rcx
    jle     .Lstore

    /* Set k = start. */
    movq    %rax, %rdx             /* rdx = k */

.Linner:
    /* If k >= end, exit inner loop. */
    cmpq    %rcx, %rdx
    jge     .Lstore

    /* Load val[k] and x[col[k]], multiply and accumulate. */
    movsd   (%r15,%rdx,8), %xmm1   /* xmm1 = val[k]       */
    movq    (%r14,%rdx,8), %rsi    /* rsi  = col[k]        */
    movsd   (%rbx,%rsi,8), %xmm2   /* xmm2 = x[col[k]]     */
    mulsd   %xmm2, %xmm1           /* xmm1 = val[k]*x[col[k]] */
    addsd   %xmm1, %xmm0           /* sum += xmm1          */

    incq    %rdx                   /* k++ */
    jmp     .Linner

.Lstore:
    /* Store sum to y[i] */
    movsd   %xmm0, (%r12,%rbp,8)

    /* Next row. */
    incq    %rbp
    jmp     .Louter

.Ldone:
    /* Restore callee-saved registers. */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
