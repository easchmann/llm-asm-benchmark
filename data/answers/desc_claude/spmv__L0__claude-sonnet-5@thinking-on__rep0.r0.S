    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* Arguments (SysV AMD64):
     *   rdi = nrows
     *   rsi = ncols      (unused, repurposed as scratch)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   y   = 7th arg, passed on the stack at 8(%rsp)
     *
     * Register plan (no callee-saved registers used, no stack frame needed):
     *   rax = y_ptr            (advances by 8 per row)
     *   rcx = col base         (constant)
     *   rdx = rowptr_ptr       (advances by 8 per row; points at rowptr[i])
     *   rsi = scratch (col[k] index)
     *   rdi = rowptr end bound (constant = rowptr_base + nrows*8)
     *   r8  = val base         (constant)
     *   r9  = x base           (constant)
     *   r10 = k   (inner loop index, rowptr[i] .. rowptr[i+1]-1)
     *   r11 = kend (= rowptr[i+1])
     */

    movq 8(%rsp), %rax          /* rax = y pointer */

    /* rdi = rowptr (rdx) + nrows (rdi) * 8  -> end bound for rowptr_ptr */
    leaq (%rdx,%rdi,8), %rdi

.Lrow_loop:
    cmpq %rdi, %rdx              /* compares rdx - rdi */
    jae .Ldone                   /* if rowptr_ptr >= end bound, finished */

    movq (%rdx), %r10            /* k    = rowptr[i]   */
    movq 8(%rdx), %r11           /* kend = rowptr[i+1]  */

    xorpd %xmm0, %xmm0           /* s = 0.0 */

.Linner_loop:
    cmpq %r11, %r10               /* compares k - kend */
    jge .Lstore                   /* if k >= kend, done with this row */

    movq (%rcx,%r10,8), %rsi      /* rsi = col[k] */
    movsd (%r8,%r10,8), %xmm1     /* xmm1 = val[k] */
    mulsd (%r9,%rsi,8), %xmm1     /* xmm1 *= x[col[k]] */
    addsd %xmm1, %xmm0            /* s += xmm1 */

    incq %r10
    jmp .Linner_loop

.Lstore:
    movsd %xmm0, (%rax)           /* y[i] = s */
    addq $8, %rax                 /* y_ptr++ */
    addq $8, %rdx                 /* rowptr_ptr++ */
    jmp .Lrow_loop

.Ldone:
    ret

    .size spmv, .-spmv
