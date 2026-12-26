    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %rbp

    /* Retrieve y from stack argument (7th arg) */
    movq    40(%rsp), %r11      /* r11 = y */

    /* Save x (arg 6 = r9) */
    movq    %r9, %r10           /* r10 = x */

    /* Save val (arg 5 = r8) */
    movq    %r8, %rsi           /* rsi = val */

    /* Save col (arg 4 = rcx) */
    movq    %rcx, %r8           /* r8 = col */

    xorq    %r12, %r12          /* r12 = row index i = 0 */

.Lloop_rows:
    cmpq    %rdi, %r12
    jge     .Ldone

    /* rowptr[i] and rowptr[i+1] */
    leaq    (%r12,%r12), %rbx  /* rbx = 2*i */
    movq    (%rdx,%rbx,8), %rbp   /* rbp = rowptr[i] */
    movq    8(%rdx,%rbx,8), %rbx  /* rbx = rowptr[i+1] */

    /* xmm0 = accumulator = 0.0 */
    xorpd   %xmm0, %xmm0

.Linner_loop:
    cmpq    %rbp, %rbx
    je      .Lstore_result

    /* col[j] */
    movq    (%r8,%rbp,8), %r13    /* r13 = col[j] (col is long, 8 bytes each) */
    /* val[j] */
    movsd   (%rsi,%rbp,8), %xmm1  /* xmm1 = val[j] */
    /* x[col[j]] */
    movsd   (%r10,%r13,8), %xmm2  /* xmm2 = x[col[j]] */

    /* accumulate */
    mulsd   %xmm2, %xmm1          /* xmm1 = val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0          /* accumulator += ... */
    incq    %rbp
    jmp     .Linner_loop

.Lstore_result:
    movsd   %xmm0, (%r11,%r12,8) /* y[i] = accumulator */
    incq    %r12
    jmp     .Lloop_rows

.Ldone:
    popq    %rbp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
