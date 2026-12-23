    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y
#
# Register usage inside the routine:
#   r12 = nrows (loop bound)
#   r13 = col
#   r14 = val
#   r15 = x
#   rbx = rowptr
#   rbp = y
#   r10 = i (row index)
#   r8  = k (inner loop index; after finishing a row it holds
#          rowptr[i+1], i.e. the start index of the next row)
#   r9  = rowptr[i+1] (end of current row)
#   xmm0 = accumulator s
#   xmm1 = val[k] * x[col[k]]
#   rax/rcx = scratch

spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes => callee stack args begin at 56(%rsp) (return addr at 48(%rsp))

    mov %rdi, %r12                # r12 = nrows
    mov %rdx, %rbx                # rbx = rowptr
    mov %rcx, %r13                # r13 = col
    mov %r8,  %r14                # r14 = val
    mov %r9,  %r15                # r15 = x
    mov 56(%rsp), %rbp            # rbp = y

    mov (%rbx), %r8               # k = rowptr[0]
    xor %r10d, %r10d              # i = 0
    test %r12, %r12
    jz .Ldone                     # nrows >= 1 guaranteed, but be safe

.Lrow_loop:
    mov 8(%rbx,%r10,8), %r9       # kend = rowptr[i+1]
    xorps %xmm0, %xmm0            # s = 0.0
    cmp %r9, %r8                  # k >= kend? (empty row)
    jae .Lstore

.Linner:
    mov (%r13,%r8,8), %rcx        # rcx = col[k]
    movsd (%r14,%r8,8), %xmm1     # xmm1 = val[k]
    mulsd (%r15,%rcx,8), %xmm1    # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0            # s += xmm1
    add $1, %r8                   # k++
    cmp %r9, %r8
    jae .Lstore                   # done with row

    # second iteration of the unrolled inner loop
    mov (%r13,%r8,8), %rcx        # rcx = col[k]
    movsd (%r14,%r8,8), %xmm1     # xmm1 = val[k]
    mulsd (%r15,%rcx,8), %xmm1    # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0            # s += xmm1
    add $1, %r8                   # k++
    cmp %r9, %r8
    jb .Linner                    # more nonzeros in this row
    # else fall through to store

.Lstore:
    movsd %xmm0, (%rbp,%r10,8)    # y[i] = s
    inc %r10                      # i++
    cmp %r12, %r10
    jb .Lrow_loop                 # while (i < nrows)

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.Lfe_end:
    .size spmv, .Lfe_end - spmv
