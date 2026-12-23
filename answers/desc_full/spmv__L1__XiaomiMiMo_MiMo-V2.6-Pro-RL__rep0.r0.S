/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     8(%rsp) = y   (stack argument)
 *
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Implementation notes
 *   - every non-zero costs exactly 3 loads (col[k], val[k], x[col[k]]),
 *     so the inner loop is driven by scalar SSE2 loads;
 *   - 4 independent accumulators remove the addsd dependency chain and
 *     let 4 elements through at a time in the main loop;
 *   - only caller-saved registers are used except r12/r15, which are
 *     saved/restored; no calls are made.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %r12
        pushq   %r15
        movq    24(%rsp), %r12              /* y = stack argument   */

        /* register map for the row loop:
             rdi = rows left          rdx   = &rowptr[i]  (advances)
             rcx = col base           r8    = val base
             r9  = x base             r12   = &y[i]       (advances)
             rsi = &col[k]  (adv.)    r15   = &val[k] (adv.)
             r10 = loop bound         r11   = &col[rowptr[i+1]]
             rax = col[k]             xmm0..3 = partial sums            */

        .p2align 4
.Lnext_row:
        movq    (%rdx), %r10                /* start = rowptr[i]     */
        movq    8(%rdx), %r11               /* end   = rowptr[i+1]   */
        addq    $8, %rdx
        leaq    (%rcx,%r10,8), %rsi         /* cp = &col[start]      */
        leaq    (%rcx,%r11,8), %r11         /* ep = &col[end]        */

        cmpq    %r11, %rsi
        jae     .Lempty_row                 /* row has no entries    */

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        leaq    (%r8,%r10,8), %r15          /* vp = &val[start]      */
        leaq    -32(%r11), %r10             /* >= 4 entries?        */
        cmpq    %r10, %rsi
        ja      .Ltail2

        .p2align 4
.Lmain4:
        movq    (%rsi), %rax
        movsd   (%r15), %xmm4
        mulsd   (%r9,%rax,8), %xmm4
        addsd   %xmm4, %xmm0

        movq    8(%rsi), %rax
        movsd   8(%r15), %xmm5
        mulsd   (%r9,%rax,8), %xmm5
        addsd   %xmm5, %xmm1

        movq    16(%rsi), %rax
        movsd   16(%r15), %xmm6
        mulsd   (%r9,%rax,8), %xmm6
        addsd   %xmm6, %xmm2

        movq    24(%rsi), %rax
        movsd   24(%r15), %xmm7
        mulsd   (%r9,%rax,8), %xmm7
        addsd   %xmm7, %xmm3

        addq    $32, %rsi
        addq    $32, %r15
        cmpq    %r10, %rsi
        jbe     .Lmain4

.Ltail2:
        leaq    -16(%r11), %r10
        cmpq    %r10, %rsi
        ja      .Ltail1
        movq    (%rsi), %rax
        movsd   (%r15), %xmm4
        mulsd   (%r9,%rax,8), %xmm4
        addsd   %xmm4, %xmm0
        movq    8(%rsi), %rax
        movsd   8(%r15), %xmm5
        mulsd   (%r9,%rax,8), %xmm5
        addsd   %xmm5, %xmm1
        addq    $16, %rsi
        addq    $16, %r15

.Ltail1:
        cmpq    %r11, %rsi
        jae     .Lreduce
.Lloop1:
        movq    (%rsi), %rax
        movsd   (%r15), %xmm4
        mulsd   (%r9,%rax,8), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %rsi
        addq    $8, %r15
        cmpq    %r11, %rsi
        jb      .Lloop1

.Lreduce:
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        jmp     .Lstore

.Lempty_row:
        xorpd   %xmm0, %xmm0

.Lstore:
        movsd   %xmm0, (%r12)
        addq    $8, %r12
        decq    %rdi
        jnz     .Lnext_row

        popq    %r15
        popq    %r12
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
