    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# 8(%rbp) = y (stack)

spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          # r12 = nrows
    movq %rsi, %r13          # r13 = ncols
    movq %rdx, %r14          # r14 = rowptr
    movq %rcx, %r15          # r15 = col
    movq %r8, %rbx           # rbx = val
    movq %r9, %r10           # r10 = x
    movq 16(%rbp), %r11      # r11 = y (offset from stack: 8(%rbp) is saved rbp, +8)
    
    # Wait, let me recalculate stack offsets.
    # After push %rbp, 8(%rbp) = return address, 16(%rbp) = first stack arg (y)
    # So movq 16(%rbp), %r11

    xorl %ecx, %ecx          # row index = 0
.Lrow_loop:
    cmpq %r12, %rcx
    jge .Ldone

    # Load row pointers
    movq (%r14,%rcx,8), %rax     # rax = rowptr[row]
    movq 8(%r14,%rcx,8), %rdx    # rdx = rowptr[row+1]

    cmpq %rdx, %rax              # if rowptr[i] == rowptr[i+1] => empty row
    je .Lempty_row

    # Initialize accumulator register (xmm0 = 0.0)
    xorpd %xmm0, %xmm0

.Lelem_loop:
    cmpq %rdx, %rax
    jge .Lstore_row

    # Get column index
    movq (%r15,%rax,8), %r9      # r9 = col[nnz]
    # Get value
    movsd (%rbx,%rax,8), %xmm1   # xmm1 = val[nnz]
    # Get x[col[nnz]]
    movsd (%r10,%r9,8), %xmm2    # xmm2 = x[col[nnz]]
    mulsd %xmm2, %xmm1           # xmm1 = val * x[col]
    addsd %xmm1, %xmm0           # acc += value

    incq %rax
    jmp .Lelem_loop

.Lstore_row:
    movsd %xmm0, (%r11,%rcx,8)   # y[row] = acc
    jmp .Lnext_row

.Lempty_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11,%rcx,8)   # y[row] = 0

.Lnext_row:
    incq %rcx
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spmv, .-spmv
