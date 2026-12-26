/* spmv : y = A * x  for a matrix A stored in CSR format.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * x86-64 System V mapping:
 *   rdi = nrows   rsi = ncols (not needed)   rdx = rowptr   rcx = col
 *   r8  = val     r9  = x                    8(%rsp) = y
 *
 * Only SSE2 is used; no calls are made and no callee-saved
 * registers are touched.  The additions are performed in exactly the
 * same order as the reference loop, so the results are bit-identical.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        movq    8(%rsp), %r11          /* r11 = &y[0]              */
        testq   %rdi, %rdi
        jle     .Lexit
        movq    %rdi, %r10             /* r10 = rows remaining     */

        .p2align 4
.Lrow:
        pxor    %xmm0, %xmm0           /* s = 0.0                  */
        movq    (%rdx), %rax           /* k0 = rowptr[i]           */
        movq    8(%rdx), %rsi          /* k1 = rowptr[i+1]         */
        subq    %rax, %rsi             /* nnz = k1 - k0            */
        jle     .Lstore                /* empty row -> y[i] = 0.0  */

        cmpq    $4, %rsi
        jl      .Ltail                 /* 1..3 entries             */

        .p2align 4
.Lloop4:
        movq    (%rcx), %rdi
        movsd   (%r8), %xmm1
        mulsd   (%r9,%rdi,8), %xmm1
        addsd   %xmm1, %xmm0

        movq    8(%rcx), %rdi
        movsd   8(%r8), %xmm1
        mulsd   (%r9,%rdi,8), %xmm1
        addsd   %xmm1, %xmm0

        movq    16(%rcx), %rdi
        movsd   16(%r8), %xmm1
        mulsd   (%r9,%rdi,8), %xmm1
        addsd   %xmm1, %xmm0

        movq    24(%rcx), %rdi
        movsd   24(%r8), %xmm1
        mulsd   (%r9,%rdi,8), %xmm1
        addsd   %xmm1, %xmm0

        addq    $32, %rcx              /* col  += 4                */
        addq    $32, %r8               /* val  += 4                */
        subq    $4, %rsi
        cmpq    $4, %rsi
        jge     .Lloop4

.Ltail:
        testq   %rsi, %rsi
        jle     .Lstore
.Ltail1:
        movq    (%rcx), %rdi
        movsd   (%r8), %xmm1
        mulsd   (%r9,%rdi,8), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rsi
        jg      .Ltail1

.Lstore:
        movsd   %xmm0, (%r11)          /* y[i] = s                 */
        addq    $8, %r11               /* y++                      */
        addq    $8, %rdx               /* rowptr++                 */
        decq    %r10
        jnz     .Lrow
.Lexit:
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
