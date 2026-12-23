# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Register assignments (System V):
#   rdi = nrows
#   rsi = ncols (not used)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y (7th arg goes on stack)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y pointer from stack
    movq  8(%rsp), %r11      # r11 = y

    # Save callee-saved registers we'll use: rbx, r12, r13, r14, r15, rbp
    pushq  %rbp
    pushq  %r15
    pushq  %r14
    pushq  %r13
    pushq  %r12
    pushq  %rbx

    # Setup:
    #   rdi = nrows (outer loop count)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   r11 = y

    # Save pointers in callee-saved registers
    movq   %rdx, %r12        # r12 = rowptr
    movq   %rcx, %r13        # r13 = col
    movq   %r8,  %r14        # r14 = val
    movq   %r9,  %r15        # r15 = x

    # Outer loop: for i = 0 to nrows-1
    # rbx = i (row index)
    xorq   %rbx, %rbx

.Lrow_loop:
    # start = rowptr[i]
    movq   8*(%r12,%rbx,1), %r10   # r10 = rowptr[i] = start
    # end = rowptr[i+1]
    leaq   1(%rbx), %rax
    movq   8*(%r12,%rax,1), %rax   # rax = rowptr[i+1] = end

    # Initialize y[i] = 0
    movapd  %xmm0, %xmm0           # xmm0 = 0.0

    # Inner loop: for k = start to end-1
    cmpq   %rax, %r10
    jae    .Lrow_done               # if start >= end, skip inner loop

.Linner_loop:
    # col_idx = col[k]
    movq   8*(%r13,%r10,1), %rbp   # rbp = col[k]

    # Load val[k]
    movsd  8*(%r14,%r10,1), %xmm1  # xmm1 = val[k]

    # Load x[col_idx]
    movsd  8*(%r15,%rbp,1), %xmm2  # xmm2 = x[col_idx]

    # Multiply and accumulate
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    # Next k
    addq   $1, %r10
    cmpq   %rax, %r10
    jl     .Linner_loop

.Lrow_done:
    # Store y[i] = xmm0
    movsd  %xmm0, 8*(%r11,%rbx,1)

    # Next row
    addq   $1, %rbx
    cmpq   %rdi, %rbx
    jl     .Lrow_loop

    # Restore registers
    popq   %rbx
    popq   %r12
    popq   %r13
    popq   %r14
    popq   %r15
    popq   %rbp
    ret

    .size spmv, .-spmv
