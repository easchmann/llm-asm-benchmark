        .text
        .globl  spmv
        .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64:  rdi=nrows  rsi=ncols  rdx=rowptr  rcx=col
#                  r8=val     r9=x       8(%rsp)=y
#
# Only baseline SSE2 is used, and the products are added to the row
# accumulator exactly in the order of the reference loop, so the result
# is bit for bit identical to the C version.
#
# Registers kept during the whole routine:
#   rbx  -> y (advancing)
#   rdx  -> rowptr (advancing, points at rowptr[i+1] after it is read)
#   rcx  -> col (fixed), r8 -> val (fixed), r9 -> x (fixed)
#   rdi  -> remaining number of rows
#   rax  -> k (index into col/val), rsi -> k_end = rowptr[i+1]
#   r10, r11 -> temporaries (column indices)
#   xmm0 -> row sum, xmm1/xmm2 -> scratch products

spmv:
        pushq   %rbx                    # callee-saved register used for y
        movq    16(%rsp), %rbx          # y (7th argument)

        testq   %rdi, %rdi              # guard against nrows <= 0
        jle     .Ldone

.Lrow:
        movq    (%rdx), %rax            # k      = rowptr[i]
        addq    $8, %rdx                # rdx now points at rowptr[i+1]
        movq    (%rdx), %rsi            # k_end  = rowptr[i+1]
        cmpq    %rsi, %rax
        jge     .Lzero                  # empty row -> y[i] = 0.0

        pxor    %xmm0, %xmm0            # s = 0.0

        .p2align 4
.Lquad:
        leaq    4(%rax), %r10           # need four entries left to take this path
        cmpq    %rsi, %r10
        ja      .Lrest

        movq    (%rcx,%rax,8), %r10     # col[k]
        movq    8(%rcx,%rax,8), %r11    # col[k+1]
        movsd   (%r9,%r10,8), %xmm1     # x[col[k]]
        movsd   (%r9,%r11,8), %xmm2     # x[col[k+1]]
        mulsd   (%r8,%rax,8), %xmm1     # val[k]   * x[col[k]]
        mulsd   8(%r8,%rax,8), %xmm2    # val[k+1] * x[col[k+1]]
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0

        movq    16(%rcx,%rax,8), %r10   # col[k+2]
        movq    24(%rcx,%rax,8), %r11   # col[k+3]
        movsd   (%r9,%r10,8), %xmm1     # x[col[k+2]]
        movsd   (%r9,%r11,8), %xmm2     # x[col[k+3]]
        mulsd   16(%r8,%rax,8), %xmm1   # val[k+2] * x[col[k+2]]
        mulsd   24(%r8,%rax,8), %xmm2   # val[k+3] * x[col[k+3]]
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0

        addq    $4, %rax
        jmp     .Lquad

.Lrest:
        cmpq    %rsi, %rax              # at most three entries left
        jge     .Lstore

.Lsingle:
        movq    (%rcx,%rax,8), %r10     # col[k]
        movsd   (%r9,%r10,8), %xmm1     # x[col[k]]
        mulsd   (%r8,%rax,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lsingle

.Lstore:
        movsd   %xmm0, (%rbx)           # y[i] = s
        addq    $8, %rbx                # y++
        decq    %rdi                    # rows left
        jg      .Lrow
        jmp     .Ldone

.Lzero:
        pxor    %xmm0, %xmm0            # empty row: exactly +0.0
        jmp     .Lstore

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
