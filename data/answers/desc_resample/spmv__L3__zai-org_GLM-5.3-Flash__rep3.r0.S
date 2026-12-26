# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols (not needed)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y  (first argument passed on the stack)
#
# CSR SpMV: y[i] = sum_{k=rowptr[i]..rowptr[i+1]-1} val[k] * x[col[k]]

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into stable registers */
    movq    %rdi, %r13          /* r13 = nrows */
    movq    %rdx, %r14          /* r14 = rowptr */
    movq    %rcx, %rbx          /* rbx = col */
    movq    %r8,  %r12          /* r12 = val */
    movq    %r9,  %r15          /* r15 = x */
    movq    56(%rsp), %rdi      /* rdi = y  (8(6 pushes) + 8(ret addr)) */

    /* Main loop over rows */
    xorq    %rax, %rax          /* rax = i = 0 */

.Lrow_loop:
    cmpq    %r13, %rax
    jge     .Ldone

    /* k_start = rowptr[i], k_end = rowptr[i+1] */
    movq    (%r14,%rax,8), %rdx     /* rdx = k = start index */
    movq    8(%r14,%rax,8), %rsi    /* rsi = end index */

    /* acc = 0.0 */
    xorps   %xmm0, %xmm0

    /* Inner loop over nonzeros of row i */
.Lnnz_loop:
    cmpq    %rsi, %rdx
    jge     .Lstore

    /* rcx = col[k] */
    movq    (%rbx,%rdx,8), %rcx

    /* xmm1 = val[k] * x[col[k]] */
    movsd   (%r12,%rdx,8), %xmm1
    mulsd   (%r15,%rcx,8), %xmm1

    /* acc += xmm1 */
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lnnz_loop

.Lstore:
    /* y[i] = acc */
    movsd   %xmm0, (%rdi,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
