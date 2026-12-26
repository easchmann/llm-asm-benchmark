# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows        rsi = ncols       rdx = rowptr
#   rcx = col          r8  = val         r9  = x
#   16(%rbp) = y         (7th argument, on the stack)
#
# Computes y[i] = sum_k val[rowptr[i]+k] * x[col[rowptr[i]+k]]
# for each row i (rows may be empty, in which case y[i] = 0).

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  16(%rbp), %r10        # r10 = y
    xor  %r12, %r12            # r12 = row index i

.Lrow_loop:
    cmp  %r12, %rdi            # i < nrows ?
    jle  .Ldone

    mov  (%rdx,%r12,8), %r11   # r11 = rowptr[i]     (start index)
    mov  8(%rdx,%r12,8), %rbx  # rbx = rowptr[i+1]   (end index)
    sub  %r11, %rbx            # rbx = number of nonzeros in this row

    lea  (%rcx,%r11,8), %r13   # r13 = &col[start]
    lea  (%r8,%r11,8), %r14    # r14 = &val[start]

    pxor %xmm0, %xmm0          # accumulator = 0.0 (also correct for empty rows)

    test %rbx, %rbx
    jle  .Lstore               # empty row -> store 0.0

.Linner:
    mov  (%r13), %rax          # rax = col[k]
    movsd (%r14), %xmm1        # xmm1 = val[k]
    movsd (%r9,%rax,8), %xmm2  # xmm2 = x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add  $8, %r13
    add  $8, %r14
    sub  $1, %rbx
    jne  .Linner

.Lstore:
    movsd %xmm0, (%r10,%r12,8) # y[i] = accumulator
    inc  %r12
    jmp  .Lrow_loop

.Ldone:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size spmv, .-spmv
