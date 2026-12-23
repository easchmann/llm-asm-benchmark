    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arg 7 (y) is at 56(%rsp): ret(8) + 6 pushes(48) = 56 */
    movq    56(%rsp), %r11      /* r11 = y */

    /* Preserve/renumber arguments we need */
    movq    %r9, %r10           /* r10 = x */
    movq    %r8, %rsi           /* rsi = val */
    movq    %rcx, %r8           /* r8  = col */
    /* rdx = rowptr, rdi = nrows */

    xorq    %r12, %r12          /* r12 = row index i = 0 */

.Lloop_rows:
    cmpq    %rdi, %r12
    jge     .Ldone

    /* Row i: j = rowptr[i] .. rowptr[i+1]-1 */
    leaq    (%r12,%r12), %rbx       /* rbx = 2*i */
    movq    (%rdx,%rbx,8), %rbp     /* rbp = rowptr[i] */
    movq    8(%rdx,%rbx,8), %rbx    /* rbx = rowptr[i+1] */

    /* xmm0 = accumulator = 0.0 */
    xorpd   %xmm0, %xmm0

.Linner_loop:
    cmpq    %rbp, %rbx
    jle     .Lstore_result

    movq    (%r8,%rbp,8), %r13      /* r13 = col[j] */
    movsd   (%rsi,%rbp,8), %xmm1    /* xmm1 = val[j] */
    movsd   (%r10,%r13,8), %xmm2    /* xmm2 = x[col[j]] */

    mulsd   %xmm2, %xmm1            /* xmm1 = val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0            /* accumulator += ... */
    incq    %rbp
    jmp     .Linner_loop

.Lstore_result:
    movsd   %xmm0, (%r11,%r12,8)   /* y[i] = accumulator */
    incq    %r12
    jmp     .Lloop_rows

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
