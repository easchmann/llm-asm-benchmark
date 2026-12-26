.globl spmv

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# Arguments:
#   rdi = nrows
#   rsi = ncols (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = at 8(%rsp) initially

spmv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13

    # Load y pointer from the stack (before any pushes)
    movq 8(%rsp), %r10          # r10 = y

    # r12 = nrows, keep for loop bound
    movq %rdi, %r12

    # rdi = row index i = 0
    xorl %edi, %edi

.Lrow_loop:
    # if (i >= nrows) goto done
    cmpq %r12, %rdi
    jge .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    movq (%rdx,%rdi,8), %rax    # rax = rowptr[i]
    leaq 1(%rdi), %r11          # r11 = i+1
    movq (%rdx,%r11,8), %rbx    # rbx = rowptr[i+1]

    # If row is empty (start == end), set y[i] = 0 and continue
    cmpq %rbx, %rax
    je  .Lzero_row

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # k = start
    movq %rax, %r11

.Lcol_loop:
    # if (k >= end) goto store_row
    cmpq %rbx, %r11
    jge .Lstore_row

    # Load val[k] and x[col[k]]
    movsd (%r8,%r11,8), %xmm1    # val[k]
    movq (%rcx,%r11,8), %r13     # col[k]
    movsd (%r9,%r13,8), %xmm2    # x[col[k]]

    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp  .Lcol_loop

.Lstore_row:
    # y[i] = sum
    movsd %xmm0, (%r10,%rdi,8)
    incq %rdi
    jmp  .Lrow_loop

.Lzero_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rdi,8)
    incq %rdi
    jmp  .Lrow_loop

.Ldone:
    # Restore callee-saved registers and return
    popq %r13
    popq %r12
    popq %rbx
    ret
