/* spmv: y = A*x, where A is stored in CSR format.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 args:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     stack[0] = y (7th argument)
 */
    .text
    .globl spmv
    .type spmv, @function
spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    /* 48 bytes pushed: return address at 48(%rsp), y at 56(%rsp) */

    mov %rdi, %r14            /* r14 = nrows */
    mov %rdx, %r15            /* r15 = rowptr */
    mov %rcx, %r12            /* r12 = col */
    mov %r8,  %r13            /* r13 = val */
    mov 56(%rsp), %rbp        /* rbp = y */
    /* r9 = x (kept as is), rsi = ncols (not needed for CSR) */

    test %r14, %r14
    je .Ldone

    xor %r10d, %r10d          /* r10 = row index i = 0 */

.Lrow:
    mov (%r15,%r10,8), %rbx   /* rbx = k      = rowptr[i]   */
    mov 8(%r15,%r10,8), %r11  /* r11 = end    = rowptr[i+1] */
    pxor %xmm0, %xmm0         /* accumulator 0 */
    pxor %xmm2, %xmm2         /* accumulator 1 (2x unrolled) */

.Lcheck:
    cmp %r11, %rbx
    jae .Lstore               /* k >= end: row finished */
    lea 1(%rbx), %rdx         /* rdx = k+1 */
    cmp %r11, %rdx
    jae .Lsingle              /* only one element left */

.Lpair:
    /* element k */
    movsd (%r13,%rbx,8), %xmm1       /* val[k] */
    mov (%r12,%rbx,8), %rax          /* col[k] */
    mulsd (%r9,%rax,8), %xmm1        /* val[k] * x[col[k]] */
    addsd %xmm1, %xmm0
    /* element k+1 */
    movsd (%r13,%rdx,8), %xmm1       /* val[k+1] */
    mov (%r12,%rdx,8), %rax          /* col[k+1] */
    mulsd (%r9,%rax,8), %xmm1        /* val[k+1] * x[col[k+1]] */
    addsd %xmm1, %xmm2
    lea 2(%rbx), %rbx                /* k += 2 */
    jmp .Lcheck

.Lsingle:
    movsd (%r13,%rbx,8), %xmm1       /* val[k] */
    mov (%r12,%rbx,8), %rax          /* col[k] */
    mulsd (%r9,%rax,8), %xmm1        /* val[k] * x[col[k]] */
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .Lcheck

.Lstore:
    addsd %xmm2, %xmm0               /* merge the two accumulators */
    movsd %xmm0, (%rbp,%r10,8)       /* y[i] = sum */
    inc %r10
    cmp %r14, %r10
    jb .Lrow

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spmv, .-spmv
