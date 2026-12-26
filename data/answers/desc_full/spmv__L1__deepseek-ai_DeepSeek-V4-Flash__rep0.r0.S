/* spmv: sparse matrix-vector multiplication in CSR format */
    .text
    .globl  spmv
    .type   spmv, @function

/* System V AMD64 calling convention:
   rdi = nrows
   rsi = ncols
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   (stack) = y
*/

spmv:
    pushq   %rbp
    movq    %rsp, %rbp          /* frame pointer */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack to 16 bytes (6 pushes = 48 + 8 = 56, +8 = 64) */

    /* Save argument registers to callee-saved */
    movq    %rdi, %r12          /* r12 = nrows */
    movq    %rsi, %r13          /* r13 = ncols (unused but kept) */
    movq    %rdx, %r14          /* r14 = rowptr */
    movq    %rcx, %r15          /* r15 = col */
    movq    %r8, %rbx           /* rbx = val */
    movq    %r9, %r10           /* r10 = x */

    /* Load y from stack: first stack arg is at rbp+16 (after push rbp, rbp = old_rsp-8) */
    movq    16(%rbp), %r11      /* r11 = y */

    xorl    %r8d, %r8d          /* r8 = row index i = 0 */
    testq   %r12, %r12
    jle     .Ldone              /* if nrows <= 0, return */

.Lrow_loop:
    movq    (%r14,%r8,8), %r9   /* start = rowptr[i] */
    movq    8(%r14,%r8,8), %rsi /* end = rowptr[i+1] */
    cmpq    %rsi, %r9
    jge     .Lrow_empty          /* if start >= end, y[i]=0 */

    xorpd   %xmm0, %xmm0         /* sum = 0.0 */
    movq    %r9, %rcx            /* k = start */

.Lcol_loop:
    movq    (%r15,%rcx,8), %rax  /* col[k] */
    movsd   (%rbx,%rcx,8), %xmm1 /* val[k] */
    mulsd   (%r10,%rax,8), %xmm1 /* val[k] * x[col[k]] */
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rsi, %rcx
    jl      .Lcol_loop

    movsd   %xmm0, (%r11,%r8,8)  /* y[i] = sum */
    jmp     .Lnext_row

.Lrow_empty:
    movq    $0, (%r11,%r8,8)     /* y[i] = 0.0 */

.Lnext_row:
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
