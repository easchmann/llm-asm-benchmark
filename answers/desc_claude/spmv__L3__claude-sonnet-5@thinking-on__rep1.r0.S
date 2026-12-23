    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Load y (7th integer argument) from the stack before touching rsp */
    movq 8(%rsp), %r10

    push %rbx

    xorq %rax, %rax            /* rax = i = 0 */
    cmp  %rdi, %rax
    jge  .Ldone                /* if nrows <= 0, nothing to do */

.Lrow_loop:
    movq (%rdx,%rax,8), %r11   /* r11 = rowptr[i]   */
    movq 8(%rdx,%rax,8), %rsi  /* rsi = rowptr[i+1] */
    xorpd %xmm0, %xmm0         /* accumulator = 0.0 */

    cmp  %rsi, %r11
    jge  .Lstore                /* empty row */

.Lnz_loop:
    movq (%rcx,%r11,8), %rbx    /* rbx = col[j] */
    movsd (%r8,%r11,8), %xmm1   /* xmm1 = val[j] */
    movsd (%r9,%rbx,8), %xmm2   /* xmm2 = x[col[j]] */
    mulsd %xmm2, %xmm1          /* xmm1 = val[j] * x[col[j]] */
    addsd %xmm1, %xmm0          /* acc += xmm1 */
    incq %r11
    cmp  %rsi, %r11
    jl   .Lnz_loop

.Lstore:
    movsd %xmm0, (%r10,%rax,8)  /* y[i] = acc */
    incq %rax
    cmp  %rdi, %rax
    jl   .Lrow_loop

.Ldone:
    pop %rbx
    ret

    .size spmv, .-spmv
