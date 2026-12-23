/*
 * spmv --  y = A * x   for a sparse matrix A stored in CSR format.
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 *   y[i] = sum over k = rowptr[i] .. rowptr[i+1]-1  of  val[k] * x[col[k]]
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val, r9 = x,  8(%rsp) = y (on entry).
 *
 * Register allocation inside the loops:
 *   rdx  = walk pointer over rowptr
 *   r12  = end pointer  &rowptr[nrows]
 *   rcx  = col base, r8 = val base, r9 = x base   (constant)
 *   r10  = walk pointer over y
 *   r11  = walk pointer over col, current row
 *   rbx  = walk pointer over val, current row
 *   rax  = number of remaining elements of the row
 *   rdi  = number of remaining groups of four
 *   rsi  = scratch: current column index
 *   xmm0..xmm3 = four partial sums (breaks the add dependency chain)
 *   xmm4 = scratch
 *
 * The four partial sums are combined at the end of each row.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12

        movq    24(%rsp), %r10                /* r10 = y                  */
        leaq    (%rdx,%rdi,8), %r12           /* r12 = &rowptr[nrows]     */

        .p2align 4
.Lnext_row:
        cmpq    %r12, %rdx
        jae     .Ldone

        movq    (%rdx), %rsi                  /* si  = rowptr[i]   = k0   */
        movq    8(%rdx), %rax                 /* rax = rowptr[i+1] = k1   */
        addq    $8, %rdx
        subq    %rsi, %rax                    /* rax = k1 - k0  (#nnz)    */
        leaq    (%rcx,%rsi,8), %r11           /* r11 = &col[k0]           */
        leaq    (%r8,%rsi,8), %rbx            /* rbx = &val[k0]           */

        vxorps  %xmm0, %xmm0, %xmm0
        vxorps  %xmm1, %xmm1, %xmm1
        vxorps  %xmm2, %xmm2, %xmm2
        vxorps  %xmm3, %xmm3, %xmm3

        movq    %rax, %rdi
        andq    $3, %rax                      /* rax = n mod 4            */
        shrq    $2, %rdi                      /* rdi = n div 4            */
        je      .Ltail

/* ------------------------------------------------------------------ */
/* main inner loop: 4 elements per iteration, 4 partial sums           */
/* ------------------------------------------------------------------ */
.Lloop4:
        movq    (%r11), %rsi
        vmovsd  (%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%r11), %rsi
        vmovsd  8(%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        movq    16(%r11), %rsi
        vmovsd  16(%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        movq    24(%r11), %rsi
        vmovsd  24(%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $32, %r11
        addq    $32, %rbx
        subq    $1, %rdi
        jne     .Lloop4

/* ------------------------------------------------------------------ */
/* remainder: at most 3 elements                                       */
/* ------------------------------------------------------------------ */
.Ltail:
        cmpq    $2, %rax
        jb      .Ltail1

        movq    (%r11), %rsi
        vmovsd  (%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%r11), %rsi
        vmovsd  8(%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        addq    $16, %r11
        addq    $16, %rbx
        subq    $2, %rax

.Ltail1:
        testq   %rax, %rax
        je      .Lstore

        movq    (%r11), %rsi
        vmovsd  (%rbx), %xmm4
        vmulsd  (%r9,%rsi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

/* ------------------------------------------------------------------ */
/* combine the partial sums and store y[i]                             */
/* ------------------------------------------------------------------ */
.Lstore:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        jmp     .Lnext_row

.Ldone:
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
