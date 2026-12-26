    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Callee-saved registers we use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* System V args:
       rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
       r8  = val,   r9  = x,      stack(0x28) = y
       Offset for y: 8 (ret) + 4 pushes*8 (32) = 40 */
    movq    40(%rsp), %r11      /* r11 = y */
    movq    %r9,  %r10          /* r10 = x */
    movq    %r8,  %rsi          /* rsi = val */
    movq    %rcx, %r8           /* r8  = col */
    /* rdx = rowptr, rdi = nrows */

    xorq    %r12, %r12          /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    /* Row i spans j = rowptr[i] .. rowptr[i+1]-1 */
    movq    (%rdx,%r12,8),  %rbp    /* rbp = rowptr[i]   (start) */
    movq    8(%rdx,%r12,8), %rbx    /* rbx = rowptr[i+1] (end)   */

    /* acc = 0.0 */
    xorpd   %xmm0, %xmm0

.Linner:
    cmpq    %rbp, %rbx
    jle     .Lstore

    movq    (%r8,%rbp,8),  %r13     /* r13 = col[j] */
    movsd   (%rsi,%rbp,8), %xmm1    /* xmm1 = val[j] */
    movsd   (%r10,%r13,8), %xmm2    /* xmm2 = x[col[j]] */
    mulsd   %xmm2, %xmm1            /* val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0
    incq    %rbp
    jmp     .Linner

.Lstore:
    movsd   %xmm0, (%r11,%r12,8)    /* y[i] = acc */
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
