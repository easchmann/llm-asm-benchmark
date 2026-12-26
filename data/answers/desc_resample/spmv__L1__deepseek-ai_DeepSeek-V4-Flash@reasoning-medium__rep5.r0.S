.text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val,
#           const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   stack (first arg) = y

spmv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # r12 = nrows
    movq %rsi, %r13          # r13 = ncols (not needed)
    movq %rdx, %r14          # r14 = rowptr
    movq %rcx, %r15          # r15 = col
    movq %r8, %rbx           # rbx = val
    movq %r9, %rbp           # rbp = x
    movq 56(%rsp), %r10      # r10 = y  (after 6 pushes, offset is 8 + 48)

    xorq %r11, %r11          # i = 0
.Lrow_loop:
    cmpq %r12, %r11
    jge .Ldone               # if i >= nrows, exit

    # Load start and end indices for row i
    movq (%r14,%r11,8), %rax # start = rowptr[i]
    movq 8(%r14,%r11,8), %rdx # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    movq %rax, %rcx          # k = start
.Linner:
    cmpq %rdx, %rcx
    jge .Linner_done         # if k >= end, exit inner loop

    # sum += val[k] * x[col[k]]
    movq (%r15,%rcx,8), %rdi   # rdi = col[k]
    movsd (%rbx,%rcx,8), %xmm1 # xmm1 = val[k]
    mulsd (%rbp,%rdi,8), %xmm1 # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0         # sum += product

    incq %rcx                  # k++
    jmp .Linner

.Linner_done:
    movsd %xmm0, (%r10,%r11,8) # y[i] = sum
    incq %r11                  # i++
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
