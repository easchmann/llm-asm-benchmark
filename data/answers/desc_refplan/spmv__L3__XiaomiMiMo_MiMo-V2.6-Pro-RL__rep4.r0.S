/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      8(%rsp) = y (7th argument, at entry rsp
 *   points at the return address, so the first stack argument is at %rsp+8).
 *
 * Only caller-saved registers are used, the stack pointer is never changed and
 * no other function is called.
 *
 * Register map inside the loops:
 *   rdi  = rows remaining
 *   rdx  = pointer to rowptr[i]      (advanced by 8 each row)
 *   r10  = pointer to y[i]           (advanced by 8 each row)
 *   rax  = k (current nonzero position)
 *   rsi  = rowptr[i+1] (end position of the row)   -- ncols is not needed
 *   r11  = col[k]
 *   xmm0 = row sum, xmm1 = temporary
 *
 * Rounding note: every product is rounded first and then added to the
 * accumulator in increasing order of k, exactly like a sequential
 *   sum += val[k] * x[col[k]];
 * (no FMA is used, so no extra precision / different rounding).
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           /* r10 = y */

.Lrow:
        movq    (%rdx), %rax            /* rax = k = rowptr[i]        */
        movq    8(%rdx), %rsi           /* rsi = rowptr[i+1] (end)    */
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0.0 (always written) */

        .p2align 4
.Lunroll:
        leaq    4(%rax), %r11           /* need at least 4 nonzeros   */
        cmpq    %rsi, %r11
        jg      .Ltail                  /* otherwise handle the tail  */

        /* element k+0 */
        movq    (%rcx,%rax,8), %r11
        vmovsd  (%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* element k+1 */
        movq    8(%rcx,%rax,8), %r11
        vmovsd  8(%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* element k+2 */
        movq    16(%rcx,%rax,8), %r11
        vmovsd  16(%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* element k+3 */
        movq    24(%rcx,%rax,8), %r11
        vmovsd  24(%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $4, %rax
        jmp     .Lunroll

        .p2align 4
.Ltail:                                 /* 0..3 remaining elements    */
        cmpq    %rsi, %rax
        jge     .Lrowdone
        movq    (%rcx,%rax,8), %r11
        vmovsd  (%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ltail

.Lrowdone:
        vmovsd  %xmm0, (%r10)           /* y[i] = sum                 */
        addq    $8, %rdx                /* next rowptr entry          */
        addq    $8, %r10                /* next y entry               */
        decq    %rdi
        jnz     .Lrow

        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
