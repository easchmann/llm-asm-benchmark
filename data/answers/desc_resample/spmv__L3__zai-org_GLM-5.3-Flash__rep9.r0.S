# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y[i] = sum_j val[j]*x[col[j]]
# for j in [rowptr[i], rowptr[i+1]).
#
# System V AMD64 calling convention:
#   %rdi = nrows   %rsi = ncols       %rdx = rowptr   %rcx = col
#   %r8  = val     %r9  = x           8(%rsp) = y
#
# Register usage (no calls are made, so scratch registers are free):
#   %rbx = nrows          (callee-saved, pushed/popped)
#   %rdi = row index
#   %rsi = col
#   %rdx = rowptr
#   %rcx = inner loop index j
#   %r8  = val
#   %r9  = x
#   %r10 = y
#   %r11 = col[j]
#   %xmm0 = scalar accumulator for current row
#   %xmm1 = product temporary

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push %rbx
    # After the push, the 7th argument (y) sits at 16(%rsp).
    mov  16(%rsp), %r10        # r10 = y
    mov  %rcx, %rsi            # rsi = col (ncols not needed any more)
    mov  %rdi, %rbx            # rbx = nrows
    xor  %edi, %edi            # i = 0

.Lrow_loop:
    pxor %xmm0, %xmm0          # acc = 0.0
    mov  (%rdx,%rdi,8), %rcx   # rcx = rowptr[i]   (start index j)
    mov  8(%rdx,%rdi,8), %rax  # rax = rowptr[i+1] (end index j, exclusive)
    cmp  %rax, %rcx
    jae  .Lstore               # empty row -> store 0.0

.Linner:
    movsd (%r8,%rcx,8), %xmm1  # xmm1 = val[j]
    mov   (%rsi,%rcx,8), %r11  # r11  = col[j]
    mulsd (%r9,%r11,8), %xmm1  # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0         # acc += val[j] * x[col[j]]
    inc   %rcx
    cmp   %rax, %rcx
    jb    .Linner

.Lstore:
    movsd %xmm0, (%r10,%rdi,8) # y[i] = acc
    inc   %rdi
    cmp   %rbx, %rdi
    jb    .Lrow_loop

    pop  %rbx
    ret
    .size spmv, .-spmv
