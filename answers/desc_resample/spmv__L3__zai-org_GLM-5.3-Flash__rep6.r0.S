# spmv: y = A * x for CSR matrix A
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   %rdi = nrows
#   %rsi = ncols (unused here)
#   %rdx = rowptr        (nrows+1 longs)
#   %rcx = col           (nonzero column indices)
#   %r8  = val           (nonzero values)
#   %r9  = x             (dense input vector)
#   16(%rsp) after push = y (7th argument, output vector)
#
# Strategy: iterate over rows; for each row advance the col/val pointers
# from rowptr[i] to rowptr[i+1] and accumulate val[k] * x[col[k]]
# with AVX scalar double ops. Rows may be empty (zero-length range).

    .text
    .globl spmv

spmv:
    push %rbx                       # save callee-saved register
    mov  16(%rsp), %rbx             # %rbx = y  (7th arg, on the stack)

.Lrow_loop:
    test %rdi, %rdi                 # any rows left?
    jz   .Ldone
    mov  (%rdx), %rax               # %rax = kstart = rowptr[i]
    mov  8(%rdx), %rsi              # %rsi = kend   = rowptr[i+1]
    add  $8, %rdx                   # advance rowptr to next row

    # Compute end-pointers (byte addresses) before offsetting rcx/r8
    mov  %rsi, %r11
    shl  $3, %r11                   # %r11 = kend * 8
    lea  (%rcx,%r11), %r10          # %r10 = &col[kend]   (end pointer)
    lea  (%r8,%r11), %r11           # %r11 = &val[kend]   (end pointer)

    # Advance col/val pointers to start of this row's data
    shl  $3, %rax                   # %rax = kstart * 8
    add  %rax, %rcx                 # %rcx = &col[kstart]
    add  %rax, %r8                  # %r8  = &val[kstart]

    vxorps %xmm0, %xmm0, %xmm0      # accumulator = 0.0
    jmp  .Lcheck

.Linner:
    mov  (%rcx), %rsi               # %rsi = col[k] (column index)
    vmovsd (%r9,%rsi,8), %xmm1      # %xmm1 = x[col[k]]
    vmulsd (%r8), %xmm1, %xmm1      # %xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0      # accumulate
    add  $8, %rcx                   # next nonzero
    add  $8, %r8
.Lcheck:
    cmp  %r10, %rcx                 # reached end of this row?
    jne  .Linner

.Lrow_end:
    vmovsd %xmm0, (%rbx)            # y[i] = accumulated sum
    add  $8, %rbx                   # advance y to next row
    dec  %rdi                       # one row done
    jnz  .Lrow_loop

.Ldone:
    pop  %rbx
    ret
