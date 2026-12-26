/* call-id: 433796 */
    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y = M x, M in CSR format.
 *
 * System V AMD64 register assignment on entry:
 *   rdi = nrows
 *   rsi = ncols (not needed: column indices come from col[])
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   [rsp+8] = y  (7th argument, on the stack)
 *
 * Register usage inside:
 *   rdi - row countdown
 *   rdx - pointer walking through rowptr (entries i and i+1)
 *   r15 - col base pointer
 *   r13 - val base pointer
 *   r14 - x base pointer
 *   r12 - write pointer into y
 *   r10 - rowptr[i]   (start index of row's nonzeros)
 *   r11 - end pointer for the row's nonzero range (in col[])
 *   rcx - running pointer into col[]
 *   r8  - running pointer into val[] (r13 + same offset as rcx)
 *   rbp - current column index (loaded from col[])
 *   xmm0 - row accumulator, xmm1 - product
 */
spmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* 6 pushes = 48 bytes; return address is at rsp+48, so the
       first stack argument (y) is at rsp+56. */
    mov     56(%rsp), %r12      /* r12 = y */
    mov     %r8,  %r13          /* r13 = val base */
    mov     %r9,  %r14          /* r14 = x base */
    mov     %rcx, %r15          /* r15 = col base */

    add     $8, %rdx            /* rdx -> &rowptr[1] */

.Lrow_loop:
    mov     -8(%rdx), %r10      /* r10 = rowptr[i]   (start) */
    mov     0(%rdx),  %r11      /* r11 = rowptr[i+1] (end)   */
    add     $8, %rdx            /* advance to next row */

    lea     (%r15,%r10,8), %rcx /* rcx = &col[rowptr[i]]   */
    lea     (%r13,%r10,8), %r8  /* r8  = &val[rowptr[i]]   */
    lea     (%r15,%r11,8), %r11 /* r11 = &col[rowptr[i+1]] */

    pxor    %xmm0, %xmm0        /* acc = 0.0 */

    cmp     %r11, %rcx
    je      .Lrow_done          /* empty row: y[i] = 0.0 */

.Linner_loop:
    mov     (%rcx), %rbp        /* j = col[k] (nonnegative) */
    movsd   (%r14,%rbp,8), %xmm1 /* xmm1 = x[j] */
    mulsd   (%r8), %xmm1        /* xmm1 *= val[k] */
    addsd   %xmm1, %xmm0        /* acc += val[k] * x[j] */
    add     $8, %rcx
    add     $8, %r8
    cmp     %r11, %rcx
    jne     .Linner_loop

.Lrow_done:
    movsd   %xmm0, (%r12)       /* y[i] = acc */
    add     $8, %r12
    dec     %rdi
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
