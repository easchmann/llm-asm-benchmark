    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Callee-saved registers we will use: rbx, rbp, r12, r13, r14 */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* System V args:
       rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
       r8  = val,   r9  = x,      stack(8th arg) = y
       Stack offsets from %rsp after 5 pushes:
         ret addr at 40(%rsp), y at 48(%rsp) */
    movq    48(%rsp), %r11      /* r11 = y */
    movq    %r9,  %rsi          /* rsi = x  (was r9) */
    movq    %r8,  %r10          /* r10 = val */
    movq    %rcx, %r8           /* r8  = col */
    movq    %rdx, %r12          /* r12 = rowptr */
    /* rdi = nrows */

    xorq    %r13, %r13          /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r13
    jge     .Ldone

    /* Row i spans j = rowptr[i] .. rowptr[i+1]-1 */
    movq    (%r12,%r13,8),  %rbp    /* rbp = rowptr[i]   (start) */
    movq    8(%r12,%r13,8), %rbx    /* rbx = rowptr[i+1] (end)   */

    /* acc = 0.0 */
    xorpd   %xmm0, %xmm0

.Linner:
    cmpq    %rbp, %rbx
    jle     .Lstore

    movq    (%r8,%rbp,8),   %r14     /* r14 = col[j] */
    movsd   (%r10,%rbp,8),  %xmm1    /* xmm1 = val[j] */
    movsd   (%rsi,%r14,8),  %xmm2    /* xmm2 = x[col[j]] */
    mulsd   %xmm2, %xmm1             /* val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0
    incq    %rbp
    jmp     .Linner

.Lstore:
    movsd   %xmm0, (%r11,%r13,8)    /* y[i] = acc */
    incq    %r13
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
