/* spmv: y = A * x, where A is in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 * System V AMD64 calling convention.
 */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved / free registers */
    movq    %rdi, %r14          /* r14 = nrows */
    movq    %rdx, %r12          /* r12 = rowptr */
    movq    %rcx, %r13          /* r13 = col */
    movq    %r8, %rbx           /* rbx = val */
    movq    %r9, %r15           /* r15 = x  */
    movq    16(%rbp), %rsi      /* rsi = y  (first stack argument) */

    /* for (i = 0; i < nrows; i++) */
    xorl    %edi, %edi          /* rdi = i = 0 */
.Lloop_rows:
    cmpq    %r14, %rdi
    jge     .Ldone

    /* start = rowptr[i], end = rowptr[i+1] */
    movq    (%r12,%rdi,8), %rcx     /* rcx = start */
    movq    8(%r12,%rdi,8), %rdx    /* rdx = end   */

    /* if (start >= end) row is empty → y[i] = 0.0 */
    cmpq    %rcx, %rdx
    jle     .Lempty_row

    /* s = 0.0 */
    xorpd   %xmm0, %xmm0

    /* for (k = start; k < end; k++) */
    movq    %rcx, %r10              /* r10 = k */
.Lloop_k:
    cmpq    %rdx, %r10
    jge     .Lend_k

    /* s += val[k] * x[col[k]] */
    movq    (%r13,%r10,8), %rax     /* rax = col[k] */
    movsd   (%r15,%rax,8), %xmm1    /* xmm1 = x[col[k]] */
    movsd   (%rbx,%r10,8), %xmm2    /* xmm2 = val[k] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .Lloop_k

.Lend_k:
    /* y[i] = s */
    movsd   %xmm0, (%rsi,%rdi,8)
    jmp     .Lnext_i

.Lempty_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rsi,%rdi,8)

.Lnext_i:
    incq    %rdi
    jmp     .Lloop_rows

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
