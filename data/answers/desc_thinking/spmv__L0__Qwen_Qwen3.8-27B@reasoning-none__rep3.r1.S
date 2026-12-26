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
    pushq %rbx       # save callee-saved
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # After pushes: [rsp]=r15, [rsp+8]=r14, [rsp+16]=r13, [rsp+24]=r12, [rsp+32]=rbx, [rsp+40]=saved rbp
    # y is now at [rsp+48] (since we pushed 5 registers after rbp)
    # Wait, let me recount:
    # Initially: [rsp]=ret addr, [rsp+8]=y
    # push rbp: [rsp]=saved rbp, [rsp+8]=ret addr, [rsp+16]=y
    # push rbx: [rsp]=saved rbx, [rsp+8]=saved rbp, [rsp+16]=ret addr, [rsp+24]=y
    # push r12: [rsp]=saved r12, [rsp+8]=saved rbx, [rsp+16]=saved rbp, [rsp+24]=ret addr, [rsp+32]=y
    # push r13: [rsp]=saved r13, ..., [rsp+40]=y
    # push r14: [rsp]=saved r14, ..., [rsp+48]=y
    # push r15: [rsp]=saved r15, [rsp+8]=saved r14, [rsp+16]=saved r13, [rsp+24]=saved r12, [rsp+32]=saved rbx, [rsp+40]=saved rbp, [rsp+48]=ret addr, [rsp+56]=y

    movq 56(%rsp), %r12      # r12 = y

    # Save args in callee-saved / scratch registers
    movq %rdi, %r13          # r13 = nrows
    movq %rdx, %r14          # r14 = rowptr
    movq %rcx, %r15          # r15 = col
    movq %r8, %rbx           # rbx   = val
    movq %r9, %rcx           # rcx   = x (we no longer need the original rcx=col, since col is in r15)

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

    movq %r10, %rsi                # rsi = k (rsi was ncols, no longer needed)

.Lspmv_inner_loop:
    # Load col[k]
    movq (%r15, %rsi, 8), %r8      # r8 = col[k]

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
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spmv, .-spmv
