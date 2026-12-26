# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M*x where M is in CSR format.
#
# Calling convention (System V AMD64 ABI):
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   %r10 = y

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register allocation:
    #   %rbx = y
    #   %r12 = rowptr
    #   %r13 = col
    #   %r14 = val
    #   %r15 = x
    #   %r12 = rowptr (same)
    #   %rax = i (row index)
    #   %r12 used for rowptr
    #   %rdi = nrows (keep in rdi for comparison)

    movq    %r10, %rbx       # rbx = y
    movq    %rdx, %r12       # r12 = rowptr
    movq    %rcx, %r13       # r13 = col
    movq    %r8,  %r14       # r14 = val
    movq    %r9,  %r15       # r15 = x

    xorl    %eax, %eax       # i = 0
    # %rdi already holds nrows

.Lrow_loop:
    # Check if i >= nrows
    cmpq    %rdi, %rax
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rcx    # rcx = rowptr[i]
    movq    8(%r12,%rax,8), %rdx   # rdx = rowptr[i+1]

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop: for k from rcx to rdx-1
    movq    %rcx, %r11            # r11 = k (current), use r11 instead of rdi to preserve rdi

.Linner_loop:
    cmpq    %rdx, %r11
    jge     .Lstore_result

    # Load col index
    movq    (%r13,%r11,8), %rsi   # rsi = col[k]

    # Load val[k]
    movsd   (%r14,%r11,8), %xmm1  # xmm1 = val[k]

    # Load x[col[k]]
    movsd   (%r15,%rsi,8), %xmm2  # xmm2 = x[col[k]]

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1           # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # xmm0 += val[k] * x[col[k]]

    incq    %r11
    jmp     .Linner_loop

.Lstore_result:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rbx,%rax,8)

    # Next row
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
