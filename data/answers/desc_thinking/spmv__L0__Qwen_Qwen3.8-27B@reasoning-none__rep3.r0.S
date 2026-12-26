# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Args:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y (7th arg on stack)
#
# Returns: void

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq %rbp
    movq %rsp, %rbp

    # Save the 7th argument (y) from stack
    # After push rbp: [rsp]=saved rbp, [rsp+8]=ret addr, [rsp+16]=y
    movq 16(%rsp), %r12      # r12 = y

    # Save args in callee-saved / scratch registers
    movq %rdi, %r13          # r13 = nrows
    movq %rdx, %r14          # r14 = rowptr
    movq %rcx, %r15          # r15 = col
    movq %r8, %rbx           # rbx   = val
    movq %r9, %rcx           # rcx   = x (we no longer need the original rcx=col)

    # r12 = y
    # r13 = nrows
    # r14 = rowptr
    # r15 = col
    # rbx = val
    # rcx = x

    testq $0, %r13
    je .Lspmv_done

    xorq %r11, %r11          # r11 = i (row index)

.Lspmv_row_loop:
    # r11 = i
    # Load start and end of row i
    leaq (%r14, %r11, 8), %rax     # &rowptr[i]
    movq (%rax), %r10               # r10 = rowptr[i] (start index k)
    movq 8(%rax), %rax              # rax = rowptr[i+1] (end index)

    # If empty row, store 0 and go to next row
    cmpq %rax, %r10
    jge .Lspmv_store_zero

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0             # xmm0 = s = 0.0

    movq %r10, %r9                 # r9 = k (scratch, we're done with x... wait, x is in rcx)
    # Actually I can reuse r9 since x is in rcx now. But let me use a different one.
    # Let me use %rsi as k counter. rsi originally had ncols which we don't need anymore.
    movq %r10, %rsi                # rsi = k

.Lspmv_inner_loop:
    # Load col[k]
    movq (%r15, %rsi, 8), %r8      # r8 = col[k]  (r8 was val, but val is in rbx now, so r8 is free)

    # Load val[k]
    movsd (%rbx, %rsi, 8), %xmm1   # xmm1 = val[k]

    # Load x[col[k]]
    movsd (%rcx, %r8, 8), %xmm2    # xmm2 = x[col[k]]

    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1              # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # xmm0 += xmm1

    addq $1, %rsi                   # k++
    cmpq %rax, %rsi                 # compare k with end
    jl .Lspmv_inner_loop            # loop if k < end

    # Store y[i] = s
    movsd %xmm0, (%r12, %r11, 8)

.Lspmv_next_row:
    addq $1, %r11                   # i++
    cmpq %r13, %r11                 # compare i with nrows
    jl .Lspmv_row_loop
    jmp .Lspmv_done

.Lspmv_store_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r12, %r11, 8)
    jmp .Lspmv_next_row

.Lspmv_done:
    popq %rbp
    ret

    .size spmv, .-spmv
