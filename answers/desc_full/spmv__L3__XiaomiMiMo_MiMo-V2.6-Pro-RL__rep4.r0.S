/*  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y);
 *
 *  CSR sparse matrix-vector product:
 *      for i = 0 .. nrows-1:
 *          y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
 *
 *  System V AMD64 ABI:
 *      rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *      r8  = val,   r9  = x,      8(%rsp) = y at entry.
 *  All callee-saved registers are preserved; no calls are made.  SSE2 only.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 6 pushes = 48 bytes -> y is now at 56(%rsp) */
        movq    56(%rsp), %rbp            /* y */
        movq    %rdx, %r12                /* rowptr */
        movq    %rcx, %r13                /* col */
        movq    %r8,  %r14                /* val */
        movq    %r9,  %r15                /* x */
        movq    %rdi, %rbx                /* nrows (ncols not needed) */

        xorq    %r11, %r11                /* i = 0 */

.Lrow_loop:
        movq    (%r12,%r11,8),  %r10      /* p   = rowptr[i] */
        movq    8(%r12,%r11,8), %rcx      /* end = rowptr[i+1] */

        xorpd   %xmm0, %xmm0              /* acc0 = 0 */
        xorpd   %xmm3, %xmm3              /* acc1 = 0 */

        leaq    -1(%rcx), %rax            /* end - 1 */
        cmpq    %rax, %r10
        jge     .Ltail                    /* row has 0 or 1 entries */

        .p2align 4
.Lpair:                                 /* process two nonzeros per iteration */
        movq    (%r13,%r10,8),  %rdx      /* j0 = col[p]   */
        movq    8(%r13,%r10,8), %rdi      /* j1 = col[p+1] */
        movsd   (%r15,%rdx,8),  %xmm1     /* x[j0] */
        movsd   (%r15,%rdi,8),  %xmm2     /* x[j1] */
        mulsd   (%r14,%r10,8),  %xmm1     /* x[j0] * val[p]   */
        mulsd   8(%r14,%r10,8), %xmm2     /* x[j1] * val[p+1] */
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm3
        addq    $2, %r10
        cmpq    %rax, %r10
        jl      .Lpair

.Ltail:                                 /* at most one remaining entry */
        cmpq    %rcx, %r10
        jge     .Lstore
        movq    (%r13,%r10,8), %rdx
        movsd   (%r15,%rdx,8), %xmm1
        mulsd   (%r14,%r10,8), %xmm1
        addsd   %xmm1, %xmm0

.Lstore:
        addsd   %xmm3, %xmm0
        movsd   %xmm0, (%rbp,%r11,8)      /* y[i] = acc */
        incq    %r11
        cmpq    %rbx, %r11
        jl      .Lrow_loop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
