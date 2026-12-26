/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR:   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * SysV AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x,
 *             y is on the stack at 8(%rsp) at entry.
 *
 * Inner loop: one pass handles 4 consecutive nonzeros.  The four column
 * indices are loaded, the matching x values are loaded with scalar loads and
 * packed into a 4-double vector (vmovsd/vmovhpd/vinsertf128), and the whole
 * 4-wide multiply-accumulate is done with AVX.  Packing the values this way
 * keeps the reduction fully vectorised without a vgatherdpd and without any
 * AVX2 gather dependency; the remaining 1-3 nonzeros of a row and rows with
 * fewer than 4 nonzeros are finished with a scalar loop into a second
 * accumulator.  Rows that have no nonzeros store +0.0.
 *
 * Registers:
 *   rbx  = y        r12 = x      r13 = col     r14 = val    r15 = rowptr
 *   rdi  = nrows    rsi = i      rdx = kend    rax = k
 *   r8/r9/r10 = column indices of the current 4-wide pass, r11 = bound.
 *   ymm8 = 4-lane accumulator of the vector pass, xmm9 = scalar tail acc.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %rbx          /* y (stack arg, after 5 pushes) */
        movq    %r9, %r12               /* x */
        movq    %rcx, %r13              /* col */
        movq    %r8, %r14               /* val */
        movq    %rdx, %r15              /* rowptr */

        xorl    %esi, %esi              /* i = 0 */

.Lrow:
        cmpq    %rdi, %rsi
        jae     .Ldone

        movq    (%r15,%rsi,8), %rax         /* k    = rowptr[i]   */
        movq    8(%r15,%rsi,8), %rdx        /* kend = rowptr[i+1] */
        cmpq    %rdx, %rax
        jae     .Lzero                      /* empty row */

        vpxor   %ymm8, %ymm8, %ymm8         /* vector accumulator  */
        vxorpd  %xmm9, %xmm9, %xmm9         /* scalar tail acc     */

        lea     3(%rax), %rcx
        cmpq    %rdx, %rcx
        jae     .Ltail                      /* fewer than 4 nonzeros */

        lea     -4(%rdx), %r11              /* last k for a full 4-wide pass */

.Lchunk4:
        /* ---- the four column indices ---- */
        movq    (%r13,%rax,8), %rcx         /* col[k]     */
        movq    8(%r13,%rax,8), %r9         /* col[k+1]   */
        movq    16(%r13,%rax,8), %r10       /* col[k+2]   */
        movq    24(%r13,%rax,8), %r8        /* col[k+3]   */

        /* ---- x[col[k..k+3]] packed into one vector ---- */
        vmovsd  (%r12,%rcx,8), %xmm2        /* [x0, 0]            */
        vmovhpd (%r12,%r9,8), %xmm2, %xmm2  /* [x0, x1]           */
        vmovsd  (%r12,%r10,8), %xmm7        /* [x2, 0]            */
        vmovhpd (%r12,%r8,8), %xmm7, %xmm7  /* [x2, x3]           */
        vinsertf128 $1, %xmm7, %ymm2, %ymm2 /* [x0, x1, x2, x3]   */

        /* ---- acc += val[k..k+3] * x[col[k..k+3]] ---- */
        vmovupd (%r14,%rax,8), %ymm3        /* [v0, v1, v2, v3]   */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8

        addq    $4, %rax
        cmpq    %r11, %rax
        jbe     .Lchunk4

        /* ---- at most 3 remaining nonzeros ---- */
.Ltail:
        cmpq    %rdx, %rax
        jae     .Lsum
        movq    (%r13,%rax,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm2
        vmulsd  (%r14,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm9, %xmm9
        incq    %rax
        jmp     .Ltail

.Lsum:
        vextractf128 $1, %ymm8, %xmm10
        vaddpd  %xmm10, %xmm8, %xmm8        /* 2 doubles */
        vunpckhpd %xmm8, %xmm8, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8        /* 1 double  */
        vaddsd  %xmm9, %xmm8, %xmm8         /* add scalar tail */
        vmovsd  %xmm8, (%rbx,%rsi,8)
        incq    %rsi
        jmp     .Lrow

.Lzero:
        movq    $0, (%rbx,%rsi,8)           /* y[i] = +0.0 */
        incq    %rsi
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
