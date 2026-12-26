# spmv: y = A * x, where A is a sparse matrix in CSR format.
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows
#   rsi = ncols            (not needed: the row bounds come from rowptr)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   stack: y (first stack argument)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers used here.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (y): after 5 pushes + return address it sits at 48(%rsp)
    # (original 8(%rsp) + 40 bytes of pushes).
    mov 48(%rsp), %r15

    xor %r12, %r12          # i = 0 (row index)

.Lrow_loop:
    cmp %r12, %rdi          # nrows - i
    jle .Ldone              # if i >= nrows, finished

    # Bounds of nonzeros of row i: j in [rowptr[i], rowptr[i+1])
    mov (%rdx,%r12,8), %rax # rax = rowptr[i]       (start index j)
    mov 8(%rdx,%r12,8), %r14# r14 = rowptr[i+1]     (end index, exclusive)

    # Accumulator for this row. Rows may be empty -> result 0.0.
    pxor %xmm0, %xmm0       # sum = 0.0

.Lnz_loop:
    cmp %r14, %rax          # j - end
    jge .Lstore             # if j >= rowptr[i+1], row is done

    # sum += val[j] * x[col[j]]
    mov (%rcx,%rax,8), %rsi     # rsi = col[j]      (long column index)
    movsd (%r8,%rax,8), %xmm1   # xmm1 = val[j]
    mulsd (%r9,%rsi,8), %xmm1   # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0          # sum += xmm1

    inc %rax                    # j++
    jmp .Lnz_loop

.Lstore:
    movsd %xmm0, (%r15,%r12,8)  # y[i] = sum
    inc %r12                    # i++
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spmv, .-spmv
