/*
 *  spmv: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 *  CSR SpMV, System V AMD64 ABI:
 *      %rdi = nrows,  %rsi = ncols,  %rdx = rowptr,  %rcx = col,
 *      %r8  = val,    %r9  = x,      8(%rsp) = y  (7th argument)
 *
 *  The sum is accumulated strictly in increasing k with scalar SSE2
 *  mulsd/addsd, matching the natural sequential evaluation order.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx                     /* save caller's rbx  */
        pushq   %r12
        pushq   %r13

        /* 7th argument y lives at 8(%rsp) on entry == 32(%rsp) now */
        movq    32(%rsp), %rbx           /* rbx = y            */

        xorq    %r12, %r12               /* r12 = 8*i (byte offset of row i) */

        .p2align 4
.Lrow:
        movq    (%rdx,%r12), %r10        /* k    = rowptr[i]       */
        movq    8(%rdx,%r12), %rax       /* kend = rowptr[i+1]     */

        xorps   %xmm0, %xmm0             /* sum = 0.0              */

        cmpq    %rax, %r10
        jge     .Lstore                  /* empty row -> y[i] = 0  */

        .p2align 4
.Linner:
        movq    (%rcx,%r10,8), %r13      /* c = col[k]             */
        movsd   (%r8,%r10,8), %xmm1      /* v = val[k]             */
        incq    %r10                     /* k++                    */
        mulsd   (%r9,%r13,8), %xmm1      /* v *= x[c]              */
        addsd   %xmm1, %xmm0             /* sum += v*x[c]          */
        cmpq    %rax, %r10
        jl      .Linner

.Lstore:
        movsd   %xmm0, (%rbx,%r12)       /* y[i] = sum             */
        addq    $8, %r12                 /* i++                    */
        decq    %rdi
        jne     .Lrow

        popq    %r13
        popq    %r12
        popq    %rbx                     /* restore caller's rbx   */
        ret

        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
