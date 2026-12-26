# x86-64 assembly implementation of spmv
# Function: void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# System V calling convention: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y=stack arg at 8(%rsp)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y pointer from stack (7th argument)
    movq 8(%rsp), %r10        # r10 = y pointer

    # Registers:
    # rdi = nrows (row counter)
    # rdx = rowptr pointer (advances by 8 each row)
    # rcx = col base
    # r8  = val base
    # r9  = x base
    # r10 = y pointer (advances by 8 each row)
    # rax = k (current nonzero index)
    # rsi = end (rowptr[i+1])
    # r11 = col[k]
    # xmm0 = sum for current row
    # xmm1 = temporary

row_loop:
    testq %rdi, %rdi
    jle end_rows

    # Load row boundaries
    movq (%rdx), %rax         # rax = rowptr[i] = k_start
    movq 8(%rdx), %rsi        # rsi = rowptr[i+1] = k_end

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    # Check if empty row
    cmpq %rax, %rsi
    je store_y

inner_loop:
    cmpq %rax, %rsi
    jge store_y

    # r11 = col[k]
    movq (%rcx, %rax, 8), %r11

    # xmm1 = val[k]
    movsd (%r8, %rax, 8), %xmm1

    # xmm1 = val[k] * x[col[k]]
    mulsd (%r9, %r11, 8), %xmm1

    # xmm0 += val[k] * x[col[k]]
    addsd %xmm1, %xmm0

    incq %rax
    jmp inner_loop

store_y:
    movsd %xmm0, (%r10)       # y[i] = sum

    # Advance pointers
    addq $8, %rdx              # rowptr -> next row
    addq $8, %r10             # y -> next element
    decq %rdi                  # rows remaining
    jmp row_loop

end_rows:
    ret

    .size spmv, .-spmv
