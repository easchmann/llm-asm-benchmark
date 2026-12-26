/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * SpMV in CSR layout:
 *     y[i] = sum_{k=rowptr[i] .. rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V AMD64 ABI:  rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *                      r8 = val, r9 = x,  y = 7th argument at 8(%rsp).
 *
 * Registers used (all caller-saved): rax (row index), rsi (running k), r10,
 * r11 (scratch / limits), rdx/rcx/r8/r9 (base pointers).
 * No callee-saved register is touched and nothing is called, therefore no
 * prologue/epilogue is needed and %rsp is unchanged for the whole function.
 *
 * The four independent accumulators break the FP add dependency chain; they
 * are combined at the end of the row (a standard re-association of the sum).
 */

        .text
        .globl  spmv
        .type   spmv, @function

        .p2align 4
spmv:
        xorl    %eax, %eax                      /* i = 0 */

        .p2align 4
.Lrow:
        cmp     %rdi, %rax
        jge     .Ldone                          /* all rows processed */

        mov     (%rdx,%rax,8), %rsi             /* k   = rowptr[i]     */
        mov     8(%rdx,%rax,8), %r11            /* ke  = rowptr[i+1]   */
        lea     -4(%r11), %r10                  /* lim = ke - 4        */

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        cmp     %r10, %rsi
        jg      .Ltail                          /* fewer than 4 entries */

        .p2align 4
.Lmain:
        mov     (%rcx,%rsi,8), %r11             /* col[k]              */
        vmovsd  (%r8,%rsi,8), %xmm4             /* val[k]              */
        vmovsd  (%r9,%r11,8), %xmm5             /* x[col[k]]           */
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        mov     8(%rcx,%rsi,8), %r11
        vmovsd  8(%r8,%rsi,8), %xmm4
        vmovsd  (%r9,%r11,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        mov     16(%rcx,%rsi,8), %r11
        vmovsd  16(%r8,%rsi,8), %xmm4
        vmovsd  (%r9,%r11,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        mov     24(%rcx,%rsi,8), %r11
        vmovsd  24(%r8,%rsi,8), %xmm4
        vmovsd  (%r9,%r11,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        add     $4, %rsi
        cmp     %r10, %rsi
        jle     .Lmain

.Ltail:
        lea     4(%r10), %r11                   /* restore ke          */
        cmp     %r11, %rsi
        je      .Lstore                         /* row finished        */

.Ltail_loop:
        mov     (%rcx,%rsi,8), %r10
        vmovsd  (%r8,%rsi,8), %xmm4
        vmovsd  (%r9,%r10,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        inc     %rsi
        cmp     %r11, %rsi
        jne     .Ltail_loop

.Lstore:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rsp,%rax,8)           /* y[i] = sum (0 if empty) */
        inc     %rax
        jmp     .Lrow

.Ldone:
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
