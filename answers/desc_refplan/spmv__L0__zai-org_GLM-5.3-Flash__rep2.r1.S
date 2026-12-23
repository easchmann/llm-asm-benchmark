/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *          const double *val, const double *x, double *y)
 *
 * System V registers on entry:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, [rsp+8] = y (seventh argument on the stack)
 */

    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* y is the 7th argument: on the stack above the return address */
    mov 8(%rsp), %r10

    /* if nrows == 0 (not expected, but safe) return immediately */
    test %rdi, %rdi
    je .Ldone

.Lrow_loop:
    /* k = rowptr[i], end = rowptr[i+1] */
    mov (%rdx), %rax
    mov 8(%rdx), %rsi

    /* sum = 0.0 */
    vxorpd %xmm0, %xmm0, %xmm0

.Linner_loop:
    cmp %rsi, %rax          /* k >= end ? */
    jae .Lstore

    /* col[k] */
    mov (%rcx,%rax,8), %r11

    /* t = val[k] */
    vmovsd (%r8,%rax,8), %xmm1
    /* t *= x[col[k]] */
    vmulsd (%r9,%r11,8), %xmm1, %xmm1
    /* sum += t */
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rax
    jmp .Linner_loop

.Lstore:
    vmovsd %xmm0, (%r10)    /* y[i] = sum (always written; y undefined on entry) */

    add $8, %rdx            /* advance rowptr to row i+1 */
    add $8, %r10            /* advance y to y[i+1] */
    dec %rdi
    jne .Lrow_loop

.Ldone:
    ret
.size spmv, .-spmv
