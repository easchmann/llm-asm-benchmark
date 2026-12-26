/*
 *  void spmv(long nrows, long ncols,
 *            const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y);
 *
 *  Compressed-sparse-row matrix-vector product:  y[i] = sum_j A[i][j] * x[j].
 *
 *  System V AMD64 arguments:
 *      %rdi = nrows        %rsi = ncols (not needed)
 *      %rdx = rowptr       %rcx = col
 *      %r8  = val          %r9  = x
 *      8(%rsp) = y
 *
 *  Register usage inside the loops:
 *      %rdi  - rows remaining
 *      %rsi  - write pointer into y
 *      %rdx  - running pointer into rowptr (points at rowptr[i+1])
 *      %rcx  - running pointer into col
 *      %r8   - running pointer into val
 *      %r9   - base of x
 *      %r12  - column position (rowptr[i], carried to the next row)
 *      %rbx  - leftover count (nnz & 3)
 *      %r10  - number of 4-element blocks
 *      %rax,%r11 - column-index temporaries
 *      %xmm0..%xmm3 - 4 independent partial sums
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        /* y is the first stack argument */
        movq    8(%rsp), %rsi
        testq   %rdi, %rdi
        jle     .Lret

        /* Start col/val at position rowptr[0] (normally 0). */
        movq    (%rdx), %r12            /* %r12 = rowptr[0] */
        addq    $8, %rdx                /* %rdx = &rowptr[1] */
        leaq    (%rcx,%r12,8), %rcx     /* col  += rowptr[0] */
        leaq    (%r8,%r12,8), %r8       /* val  += rowptr[0] */

        pushq   %rbx
        pushq   %r12

        .p2align 4, 0x90, 15
.Lrow:
        movq    (%rdx), %r10            /* rowptr[i+1] */
        addq    $8, %rdx
        subq    %r12, %r10              /* nnz = rowptr[i+1] - rowptr[i] */
        addq    %r10, %r12              /* advance column position */
        movq    %r10, %rbx
        andq    $3, %rbx                /* tail count = nnz & 3 */
        shrq    $2, %r10                /* block count = nnz >> 2 */

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        testq   %r10, %r10
        je      .Ltail

        .p2align 4, 0x90, 15
.Lblk4:
        movq    (%rcx), %rax            /* col[k]   */
        movq    8(%rcx), %r11           /* col[k+1] */
        movsd   (%r9,%rax,8), %xmm4     /* x[col[k]]   */
        movsd   (%r9,%r11,8), %xmm5     /* x[col[k+1]] */
        movq    16(%rcx), %rax          /* col[k+2] */
        movq    24(%rcx), %r11          /* col[k+3] */
        mulsd   (%r8), %xmm4            /* *= val[k]   */
        movsd   (%r9,%rax,8), %xmm6     /* x[col[k+2]] */
        mulsd   8(%r8), %xmm5           /* *= val[k+1] */
        movsd   (%r9,%r11,8), %xmm7     /* x[col[k+3]] */
        mulsd   16(%r8), %xmm6          /* *= val[k+2] */
        addsd   %xmm4, %xmm0
        mulsd   24(%r8), %xmm7          /* *= val[k+3] */
        addsd   %xmm5, %xmm1
        addsd   %xmm6, %xmm2
        addsd   %xmm7, %xmm3
        addq    $32, %rcx
        addq    $32, %r8
        decq    %r10
        jne     .Lblk4

.Ltail:
        testq   %rbx, %rbx
        je      .Lstore
.Lone:
        movq    (%rcx), %rax
        addq    $8, %rcx
        movsd   (%r9,%rax,8), %xmm4
        mulsd   (%r8), %xmm4
        addq    $8, %r8
        addsd   %xmm4, %xmm0
        decq    %rbx
        jne     .Lone

.Lstore:
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        movsd   %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jne     .Lrow

        popq    %r12
        popq    %rbx
.Lret:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
