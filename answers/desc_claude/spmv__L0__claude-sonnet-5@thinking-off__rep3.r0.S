/* spmv.S
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * Integer args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
 * y is passed on the stack at 8(%rsp) at function entry (7th int arg).
 *
 * Register plan inside the function:
 *   r12 = nrows
 *   r13 = rowptr
 *   r14 = col
 *   r15 = val
 *   rbx = x
 *   rbp = y
 *   rax = i (row index)
 *   r10 = k (current nz index)
 *   r11 = end (rowptr[i+1])
 *   r9  = scratch (reused for col index / addresses)
 *   xmm0 = accumulator sum, xmm1 = temp
 */

    .globl spmv
    .text
    .p2align 4
spmv:
    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* y was at 8(%rsp) before pushes; after 6 pushes (48 bytes) + original
     * return address (8 bytes) already accounted for by 8(%rsp) at entry.
     * Now stack pointer has moved down by 48 bytes, so y is at
     * 8(%rsp) + 48 = 56(%rsp).
     */
    movq    56(%rsp), %rbp        /* rbp = y */

    movq    %rdi, %r12            /* r12 = nrows */
    movq    %rdx, %r13            /* r13 = rowptr */
    movq    %rcx, %r14            /* r14 = col */
    movq    %r8,  %r15            /* r15 = val */
    movq    %r9,  %rbx            /* rbx = x */

    testq   %r12, %r12
    jle     .Lret

    xorq    %rax, %rax            /* i = 0 */
    movq    (%r13), %r10          /* r10 = rowptr[0] = k for row 0 */

.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Lret

    movq    8(%r13,%rax,8), %r11  /* r11 = rowptr[i+1] = end */
    xorpd   %xmm0, %xmm0          /* sum = 0.0 */

    cmpq    %r11, %r10
    jge     .Lstore               /* no nonzeros in this row */

    /* Process 2 nonzeros at a time while possible */
.Lk_loop2:
    movq    %r11, %r9
    subq    %r10, %r9
    cmpq    $2, %r9
    jl      .Lk_loop1

    /* load col indices k and k+1 */
    movq    (%r14,%r10,8), %rcx      /* col[k] */
    movq    8(%r14,%r10,8), %rdx     /* col[k+1] */

    movsd   (%r15,%r10,8), %xmm1     /* val[k] */
    movsd   8(%r15,%r10,8), %xmm2    /* val[k+1] */

    movsd   (%rbx,%rcx,8), %xmm3     /* x[col[k]] */
    movsd   (%rbx,%rdx,8), %xmm4     /* x[col[k+1]] */

    mulsd   %xmm3, %xmm1
    mulsd   %xmm4, %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    addq    $2, %r10
    jmp     .Lk_loop2

.Lk_loop1:
    cmpq    %r11, %r10
    jge     .Lstore

    movq    (%r14,%r10,8), %rcx      /* col[k] */
    movsd   (%r15,%r10,8), %xmm1     /* val[k] */
    movsd   (%rbx,%rcx,8), %xmm3     /* x[col[k]] */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .Lk_loop1

.Lstore:
    movsd   %xmm0, (%rbp,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
