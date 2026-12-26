    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, stack: 8(%rsp) = y

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8,  %r15          # val
    movq    16(%rbp), %rax      # y (since we pushed 5 regs + return addr)
    movq    %r9,  %rbx          # x  (keep in rbx for indexing)

    xorl    %r10d, %r10d        # row index i = 0
.Lrow_loop:
    cmpq    %r12, %r10          # i < nrows?
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%r10,8), %r8  # start = rowptr[i]
    movq    8(%r13,%r10,8), %r9 # end   = rowptr[i+1]

    xorpd   %xmm0, %xmm0        # sum = 0.0 (scalar)

    cmpq    %r9, %r8            # if start >= end, skip inner loop
    jge     .Lstore_row

    # Loop over nonzeros in row i
    movq    %r8, %r11           # k = start
.Lnnz_loop:
    movq    (%r14,%r11,8), %rax # col[k]
    movsd   (%r15,%r11,8), %xmm1 # val[k]
    movsd   (%rbx,%rax,8), %xmm2 # x[col[k]]
    mulsd   %xmm1, %xmm2        # val[k] * x[col[k]]
    addsd   %xmm2, %xmm0        # sum += that
    incq    %r11
    cmpq    %r9, %r11
    jl      .Lnnz_loop

.Lstore_row:
    # y[i] = sum
    movq    16(%rbp), %rax      # reload y pointer
    movsd   %xmm0, (%rax,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv
