/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *                 r8  = val,    r9  = x,     8(%rsp) = y
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * The rowptr cursor advances one element (8 bytes) per row: row i reads
 * rowptr[i] and rowptr[i+1], so after processing the row the cursor has to
 * point at rowptr[i+1] for the next iteration.
 *
 * The summation is performed strictly in increasing k order (products may be
 * computed out of order to hide load latency, but each product is rounded
 * exactly like the C expression and all additions are applied in order), so
 * the results are bitwise identical to the reference C loop.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register map:
           rbx = rows left,    rdi = rowptr cursor,  rcx = col base,
           r8  = val base,     r9  = x base,         r15 = y cursor,
           rax, rsi, rdx, r10..r14, xmm0..xmm7 = scratch */
        movq    %rdi, %rbx              /* nrows                          */
        movq    %rdx, %rdi              /* rowptr cursor                  */
        movq    48(%rsp), %r15          /* y (8 + 5 pushed registers)     */

        testq   %rbx, %rbx
        jle     .Lret

        .p2align 4
.Lrow:
        movq    (%rdi), %rax            /* k0 = rowptr[i]                 */
        movq    8(%rdi), %rdx           /* k1 = rowptr[i+1]               */
        addq    $8, %rdi                /* next row of rowptr             */
        subq    %rax, %rdx              /* n = k1 - k0                    */
        leaq    (%rcx,%rax,8), %r12     /* &col[k0]                       */
        leaq    (%r8,%rax,8), %r13      /* &val[k0]                       */

        xorpd   %xmm0, %xmm0            /* s = 0.0                        */
        testq   %rdx, %rdx
        jle     .Lstore                 /* empty row -> store 0.0         */

        movq    %rdx, %rsi
        andq    $3, %rdx                /* tail = n % 4                   */
        shrq    $2, %rsi                /* nb   = n / 4                   */
        testq   %rsi, %rsi
        jz      .Ltail

        .p2align 4
.Lblk:                                  /* 4 entries at a time            */
        movq    (%r12), %rax
        movq    8(%r12), %r10
        movq    16(%r12), %r11
        movq    24(%r12), %r14
        movsd   (%r13), %xmm4
        movsd   8(%r13), %xmm5
        movsd   16(%r13), %xmm6
        movsd   24(%r13), %xmm7
        mulsd   (%r9,%rax,8), %xmm4
        mulsd   (%r9,%r10,8), %xmm5
        mulsd   (%r9,%r11,8), %xmm6
        mulsd   (%r9,%r14,8), %xmm7
        addq    $32, %r12
        addq    $32, %r13
        addsd   %xmm4, %xmm0            /* s updated strictly in k order  */
        addsd   %xmm5, %xmm0
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm0
        decq    %rsi
        jnz     .Lblk

.Ltail:
        testq   %rdx, %rdx
        jz      .Lstore

        .p2align 4
.Ltailloop:                             /* 0..3 remaining entries         */
        movq    (%r12), %rax
        movsd   (%r13), %xmm4
        mulsd   (%r9,%rax,8), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %r12
        addq    $8, %r13
        decq    %rdx
        jnz     .Ltailloop

.Lstore:
        movsd   %xmm0, (%r15)           /* y[i] = s                       */
        addq    $8, %r15
        decq    %rbx
        jnz     .Lrow

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
