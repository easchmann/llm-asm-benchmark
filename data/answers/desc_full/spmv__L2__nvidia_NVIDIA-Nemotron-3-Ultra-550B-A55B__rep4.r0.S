/* spmv.s - Sparse Matrix-Vector Multiplication (CSR format) */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y) */

.section .text
.global spmv
.type spmv, @function
spmv:
    /* Load the 7th argument (y) before we push callee-saved registers */
    movq    8(%rsp), %r10          # y

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for the duration of the loops */
    movq    %rdi, %r11             # nrows
    movq    %rdx, %r12             # rowptr
    movq    %rcx, %r13             # col
    movq    %r8,  %r14             # val
    movq    %r9,  %r15             # x
    /* %r10 already holds y */

    /* Row index i in %rbx, start at 0 */
    xorq    %rbx, %rbx

.Lloop_rows:
    cmpq    %r11, %rbx
    jge     .Lend_rows

    /* start = rowptr[i], end = rowptr[i+1] */
    movq    (%r12, %rbx, 8), %rax          # start
    movq    8(%r12, %rbx, 8), %rcx         # end
    subq    %rax, %rcx                     # count = end - start
    jle     .Lrow_empty                    # empty row

    /* Initialize accumulator */
    xorpd   %xmm0, %xmm0                   # sum = 0.0

    /* Use %rsi as running index j */
    movq    %rax, %rsi

    /* Unroll inner loop by 2 */
.Linner_loop:
    cmpq    $1, %rcx
    jle     .Linner_remainder

    /* First element */
    movq    (%r13, %rsi, 8), %rdi          # col[j]
    movsd   (%r14, %rsi, 8), %xmm1         # val[j]
    movsd   (%r15, %rdi, 8), %xmm2         # x[col]
    mulsd   %xmm2, %xmm1                   # val * x
    addsd   %xmm1, %xmm0                   # sum +=

    /* Second element */
    movq    8(%r13, %rsi, 8), %rdi         # col[j+1]
    movsd   8(%r14, %rsi, 8), %xmm1        # val[j+1]
    movsd   (%r15, %rdi, 8), %xmm2         # x[col]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $2, %rsi
    subq    $2, %rcx
    jmp     .Linner_loop

.Linner_remainder:
    testq   %rcx, %rcx
    jz      .Lstore_sum

    /* One element left */
    movq    (%r13, %rsi, 8), %rdi
    movsd   (%r14, %rsi, 8), %xmm1
    movsd   (%r15, %rdi, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

.Lstore_sum:
    movsd   %xmm0, (%r10, %rbx, 8)         # y[i] = sum

.Lrow_empty:
    incq    %rbx
    jmp     .Lloop_rows

.Lend_rows:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
