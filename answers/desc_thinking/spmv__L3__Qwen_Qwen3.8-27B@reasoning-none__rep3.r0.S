    .file   "spmv.S"
    .globl  spmv
    .text
    .p2align 4
    .type   spmv, @function

# spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   7th arg (y) on stack at [rsp+8] on entry

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbx      # rbx = x
    # y is 7th arg: at entry [rsp+8], after 6 pushes (48 bytes), at [rsp+56]
    movq    56(%rsp), %r10  # r10 = y

    # Check if nrows is 0
    cmpq    $0, %r12
    je      .Ldone

    # i = 0
    xorq    %rcx, %rcx      # rcx = i (row index)

.Lrow_loop:
    # If i >= nrows, done
    cmpq    %r12, %rcx
    jge     .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r13, %rcx, 8), %rdx   # rdx = rowptr[i] = start
    leaq    1(%rcx), %rsi           # rsi = i+1
    movq    (%r13, %rsi, 8), %r11   # r11 = rowptr[i+1] = end

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0            # xmm0 = 0.0

    # If start == end, empty row, store 0.0 and move on
    cmpq    %rdx, %r11
    je      .Lstore_y

    # Inner loop: j from start to end-1
    movq    %rdx, %rsi              # rsi = j

.Linner_loop:
    cmpq    %r11, %rsi
    jge     .Lstore_y

    # col_j = col[j]
    movq    (%r14, %rsi, 8), %r8    # r8 = col[j]
    # val_j = val[j]
    movsd   (%r15, %rsi, 8), %xmm1  # xmm1 = val[j]
    # x_col = x[col_j]
    movsd   (%rbx, %r8, 8), %xmm2   # xmm2 = x[col_j]
    # product = val_j * x_col
    mulsd   %xmm2, %xmm1            # xmm1 = val[j] * x[col[j]]
    # accumulate
    addsd   %xmm1, %xmm0            # xmm0 += product
    incq    %rsi                    # j++
    jmp     .Linner_loop

.Lstore_y:
    # Store y[i] = xmm0
    movsd   %xmm0, (%r10, %rcx, 8)

    incq    %rcx                    # i++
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
    .section .note.GNU-stack,"",@progbits
