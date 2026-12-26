#
#  void spmv(long nrows, long ncols,
#            const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
#  CSR: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
#  Register allocation
#      rdi  nrows  ->  rbx   (row counter)
#      rsi  ncols      (unused)
#      rdx  rowptr ->  r12   (walks through rowptr[])
#      rcx  col    ->  r13   (base)
#      r8   val    ->  r14   (base)
#      r9   x      ->  r15   (base)
#      8(%rsp) y   ->  rbp   (walks through y[])
#
#  The dot product of a row is accumulated with four independent scalar
#  add chains (xmm0..xmm3) so the four-cycle add latency is hidden; the
#  partial sums are merged at the end of the row.
#
        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12              # rowptr
        movq    %rcx, %r13              # col
        movq    %r8,  %r14              # val
        movq    %r9,  %r15              # x
        movq    56(%rsp), %rbp          # y  (7th argument)
        movq    %rdi, %rbx              # nrows (>= 1, but stay safe)

        testq   %rbx, %rbx
        jz      .Ldone

        .p2align 4
.Lrow:                                  # ---- one row ----------------
        movq    (%r12), %rcx            # k  = rowptr[i]
        movq    8(%r12), %rdx           # e  = rowptr[i+1]
        addq    $8, %r12
        movq    %rdx, %r8
        subq    %rcx, %r8               # n  = e - k        (nnz of row)

        pxor    %xmm0, %xmm0            # accumulator 0
        pxor    %xmm1, %xmm1            # accumulator 1
        pxor    %xmm2, %xmm2            # accumulator 2
        pxor    %xmm3, %xmm3            # accumulator 3

        cmpq    $4, %r8
        jb      .Ltail

        .p2align 4
.Lu4:                                   # ---- 4 nonzeros per pass ----
        movq    0(%r13,%rcx,8), %rax    # col[k]
        movsd   0(%r14,%rcx,8), %xmm4   # val[k]
        mulsd   (%r15,%rax,8), %xmm4    # val[k] * x[col[k]]
        addsd   %xmm4, %xmm0

        movq    8(%r13,%rcx,8), %rax
        movsd   8(%r14,%rcx,8), %xmm5
        mulsd   (%r15,%rax,8), %xmm5
        addsd   %xmm5, %xmm1

        movq    16(%r13,%rcx,8), %rax
        movsd   16(%r14,%rcx,8), %xmm6
        mulsd   (%r15,%rax,8), %xmm6
        addsd   %xmm6, %xmm2

        movq    24(%r13,%rcx,8), %rax
        movsd   24(%r14,%rcx,8), %xmm7
        mulsd   (%r15,%rax,8), %xmm7
        addsd   %xmm7, %xmm3

        addq    $4, %rcx
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lu4

.Ltail:                                 # ---- remaining 0..3 entries --
        testq   %r8, %r8
        jz      .Lacc
.Ltail1:
        movq    (%r13,%rcx,8), %rax
        movsd   (%r14,%rcx,8), %xmm4
        mulsd   (%r15,%rax,8), %xmm4
        addsd   %xmm4, %xmm0
        addq    $1, %rcx
        subq    $1, %r8
        jnz     .Ltail1

.Lacc:                                  # ---- merge and store --------
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%rbp)
        addq    $8, %rbp

        subq    $1, %rbx
        jnz     .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
