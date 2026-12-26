/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *          const double *val, const double *x, double *y)
 *
 * CSR sparse matrix-vector product.
 *
 * Register assignment (System V AMD64):
 *   rdi: remaining row count
 *   rsi: scratch (rowptr entries / column indices)
 *   rdx: current pointer into rowptr (points at rowptr[i])
 *   rcx: current pointer into col (and val, kept in sync)
 *   r8 : current pointer into val
 *   r9 : x
 *   rax: y (出发点 loaded from stack)
 *   r10: end pointer of current row (in col/val arrays)
 *   rbp: stop pointer for the 4-wide main loop
 *   rbx: base pointer of col (used to translate rowptr indices to pointers)
 *   xmm0..xmm3: accumulators, xmm4: temp
 */
        .text
        .globl spmv
        .p2align 4
spmv:
        mov     8(%rsp), %rax           /* y (7th argument, on the stack) */
        push    %rbx
        push    %rbp
        mov     %rcx, %rbx              /* col base pointer */
        mov     (%rdx), %rsi            /* rowptr[0] (need not be 0) */
        lea     (%rbx,%rsi,8), %rcx     /* col  + rowptr[0] */
        lea     (%r8,%rsi,8), %r8       /* val  + rowptr[0] */

        .p2align 4
.Lrow:
        mov     8(%rdx), %rsi           /* rowptr[i+1] */
        lea     (%rbx,%rsi,8), %r10     /* end pointer of row i */
        vxorps  %xmm0, %xmm0, %xmm0
        vxorps  %xmm1, %xmm1, %xmm1
        vxorps  %xmm2, %xmm2, %xmm2
        vxorps  %xmm3, %xmm3, %xmm3
        lea     -32(%r10), %rbp         /* stop pointer for 4-wide loop */
        cmp     %rbp, %rcx
        jae     .Ltail

        .p2align 4
.Lmain4:
        mov     (%rcx), %rsi
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  (%r8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        mov     8(%rcx), %rsi
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  8(%r8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        mov     16(%rcx), %rsi
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  16(%r8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        mov     24(%rcx), %rsi
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  24(%r8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        add     $32, %rcx
        add     $32, %r8
        cmp     %rbp, %rcx
        jb      .Lmain4

.Ltail:
        cmp     %r10, %rcx
        jae     .Lrowend
.Ltail_loop:
        mov     (%rcx), %rsi
        vmovsd  (%r9,%rsi,8), %xmm4
        vmulsd  (%r8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $8, %rcx
        add     $8, %r8
        cmp     %r10, %rcx
        jb      .Ltail_loop

.Lrowend:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        add     $8, %rdx                /* advance to rowptr[i+1] */
        dec     %rdi
        jne     .Lrow

        pop     %rbp
        pop     %rbx
        ret
        .type   spmv, @function
        .size   spmv, .-spmv
