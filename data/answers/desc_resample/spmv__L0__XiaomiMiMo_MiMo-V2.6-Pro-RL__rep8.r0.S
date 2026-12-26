/*
 * spmv(nrows, ncols, rowptr, col, val, x, y)
 *
 *   y[i] = sum_{k=rowptr[i]..rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * CSR format: rowptr has nrows+1 longs, col and val have rowptr[nrows] entries,
 * x has ncols doubles, y has nrows doubles (output only).
 *
 * System V AMD64 calling convention:
 *   rdi = nrows    rsi = ncols    rdx = rowptr    rcx = col
 *   r8  = val      r9  = x        8(%rsp) = y
 *
 * The row sums are accumulated strictly left to right, exactly matching the
 * reference double precision evaluation (one rounding of the product followed
 * by one rounding of the accumulation per nonzero).
 *
 * No external function is called; only the callee saved register %rbx is used
 * (as a temporary index register) and it is saved/restored.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %rsi           /* rsi = &y[0] (7th argument)  */
        pushq   %rbx                    /* temporary index register    */

        /*
         * Live registers inside the loops:
         *   rdi  = &rowptr[i]        rsi = &y[i]
         *   rdx  = col                rcx = val
         *   r8   = x                  r9  = rows still to do
         *   rax  = &val[k]           r11 = &col[k]
         *   r10  = nonzeros left in the current row
         *   rbx  = col[k] (scratch)  xmm0 = running sum s
         */

        .p2align 4
.Lrow_loop:
        movq    (%rdi), %rax            /* k0 = rowptr[i]              */
        movq    8(%rdi), %r10           /* k1 = rowptr[i+1]            */
        addq    $8, %rdi
        subq    %rax, %r10              /* n = k1 - k0                 */
        leaq    (%rdx,%rax,8), %r11     /* r11 = &col[k0]              */
        leaq    (%rcx,%rax,8), %rax     /* rax = &val[k0]              */
        xorps   %xmm0, %xmm0            /* s = 0.0                     */
        testq   %r10, %r10
        jle     .Lrow_store             /* empty or inverted row       */
        cmpq    $4, %r10
        jl      .Lrow_tail

        .p2align 4
.Lrow_bulk:                             /* 4 nonzeros per iteration    */
        movq    (%r11), %rbx            /* products are computed first */
        movsd   (%rax), %xmm1           /* so that only the additions  */
        mulsd   (%r8,%rbx,8), %xmm1     /* form the long dependency    */
        movq    8(%r11), %rbx           /* chain                       */
        movsd   8(%rax), %xmm2
        mulsd   (%r8,%rbx,8), %xmm2
        movq    16(%r11), %rbx
        movsd   16(%rax), %xmm3
        mulsd   (%r8,%rbx,8), %xmm3
        movq    24(%r11), %rbx
        movsd   24(%rax), %xmm4
        mulsd   (%r8,%rbx,8), %xmm4
        addsd   %xmm1, %xmm0            /* accumulate in row order     */
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Lrow_bulk
        testq   %r10, %r10
        jle     .Lrow_store

        .p2align 4
.Lrow_tail:                             /* 1 .. 3 nonzeros left        */
        movq    (%r11), %rbx
        movsd   (%rax), %xmm1
        mulsd   (%r8,%rbx,8), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rax
        addq    $8, %r11
        decq    %r10
        jnz     .Lrow_tail

.Lrow_store:
        movsd   %xmm0, (%rsi)           /* y[i] = s                    */
        addq    $8, %rsi
        decq    %r9
        jnz     .Lrow_loop

        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
