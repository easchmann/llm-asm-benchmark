/*
 * spmv: y[i] = sum over k = rowptr[i] to rowptr[i+1]-1 of val[k] * x[col[k]]
 * CSR format. Uses SSE2 scalar double instructions.
 * System V AMD64 calling convention.
 */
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

    /* Load y from stack (original argument #7) */
    movq    56(%rsp), %rbx      /* y */

    /* Save pointer arguments in callee-saved registers */
    movq    %rdx, %r12          /* rowptr */
    movq    %rcx, %r13          /* col */
    movq    %r8,  %r14          /* val */
    movq    %r9,  %r15          /* x */

    movq    %rdi, %rbp          /* nrows */

    xorl    %esi, %esi          /* i = 0 */

.Lrow_loop:
    cmpq    %rsi, %rbp
    jle     .Ldone              /* if (i >= nrows) done */

    /* start = rowptr[i], end = rowptr[i+1] */
    movq    (%r12,%rsi,8), %rax   /* start */
    movq    8(%r12,%rsi,8), %rdx  /* end */

    cmpq    %rax, %rdx
    je      .Lempty_row         /* if start == end, y[i] = 0 */

    /* initialize sum = 0.0 */
    xorpd   %xmm0, %xmm0

    movq    %rax, %rcx          /* k = start */

.Lk_loop:
    cmpq    %rcx, %rdx
    jle     .Lrow_done          /* if (k >= end) exit inner loop */

    /* load val[k] */
    movsd   (%r14,%rcx,8), %xmm1

    /* load col[k] */
    movq    (%r13,%rcx,8), %r8

    /* load x[col[k]] */
    movsd   (%r15,%r8,8), %xmm2

    /* sum += val[k] * x[col[k]] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lk_loop

.Lrow_done:
    movsd   %xmm0, (%rbx,%rsi,8)   /* y[i] = sum */
    incq    %rsi
    jmp     .Lrow_loop

.Lempty_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rsi,8)   /* y[i] = 0 */
    incq    %rsi
    jmp     .Lrow_loop

.Ldone:
    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
