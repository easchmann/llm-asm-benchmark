    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   7th arg (y) is on the stack at [%rsp] on entry

spmv:
    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # After these pushes, the 7th argument (y) is at [%rsp+8*5] = [%rsp+40]
    # Because we pushed 5 registers: r15, r14, r13, r12, rbx
    # Original stack: [rsp] = y, [rsp+8] = 8th arg, etc.
    # After pushing r15: [rsp]=r15, [rsp+8]=y
    # After pushing r14: [rsp]=r14, [rsp+8]=r15, [rsp+16]=y
    # After pushing r13: [rsp]=r13, [rsp+8]=r14, [rsp+16]=r15, [rsp+24]=y
    # After pushing r12: [rsp]=r12, [rsp+8]=r13, [rsp+16]=r14, [rsp+24]=r15, [rsp+32]=y
    # After pushing rbx: [rsp]=rbx, [rsp+8]=r12, [rsp+16]=r13, [rsp+24]=r14, [rsp+32]=r15, [rsp+40]=y

    # Save arguments
    mov %rdi, %r12          # r12 = nrows
    # rsi = ncols (not needed for computation, but saved in case)
    mov %rdx, %r13          # r13 = rowptr
    mov %rcx, %r14          # r14 = col
    # r8 = val, r9 = x are still valid

    # Load y pointer from stack
    mov 40(%rsp), %r15      # r15 = y

    # i = 0
    xor %rbx, %rbx

    .Lrow_loop:
    cmp %r12, %rbx          # i < nrows?
    jge .Ldone

    # rowptr[i] and rowptr[i+1]
    lea (%r13, %rbx, 8), %rax
    mov (%rax), %r10        # r10 = rowptr[i] = start of nonzeros for row i
    mov 8(%r13, %rbx, 8), %r11  # r11 = rowptr[i+1] = end of nonzeros for row i

    # y[i] = 0 initially (we'll accumulate)
    xorpd %xmm0, %xmm0

    # j from r10 to r11-1
    .Lnnz_loop:
    cmp %r11, %r10
    jge .Lnext_row

    # col_idx = col[j]
    mov (%r14, %r10, 8), %r8
    # val_j = val[j]
    movsd (%r8, %r10, 8), %xmm1
    # x_val = x[col_idx]
    movsd (%r9, %r8, 8), %xmm2
    # product = val_j * x_val
    mulsd %xmm2, %xmm1
    # y[i] += product
    addsd %xmm1, %xmm0

    inc %r10
    jmp .Lnnz_loop

    .Lnext_row:
    # Store accumulated result to y[i]
    movsd %xmm0, (%r15, %rbx, 8)

    inc %rbx
    jmp .Lrow_loop

    .Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spmv, .-spmv
