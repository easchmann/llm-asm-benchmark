# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V calling convention):
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   7th arg (y) is on the stack at [%rsp] at function entry

    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we will use
    # We use: r12, r13, r14, r15, rbx
    # Also need to be careful with rsp alignment

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At this point, %rsp has been decremented by 40 bytes (5 * 8).
    # The 7th argument (y) is at [%rsp + 40] (since we pushed 5 registers)
    # But wait, at function entry, before any pushes, %rsp pointed to the 7th arg.
    # After 5 pushes, %rsp is at original_rsp - 40.
    # So y is at [%rsp + 40]

    movq    40(%rsp), %r12    # r12 = y (7th arg)

    # Now:
    # rdi = nrows
    # rsi = ncols (not used directly in computation, but passed)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r12 = y

    # Check if nrows == 0 (problem says at least 1, but be safe)
    testq   %rdi, %rdi
    jle     .Ldone

    # Main loop: for each row i from 0 to nrows-1
    # Registers:
    #   r13 = i (row index)
    #   r14 = start of row i (rowptr[i])
    #   r15 = end of row i (rowptr[i+1])
    #   rax = j (inner loop index)

    movq    $0, %r13            # i = 0
    movq    (%rdx), %r14        # rowptr[0]
    movq    8(%rdx), %r15       # rowptr[1]

.Lrow_loop:
    # Accumulate y[i] = sum_{j from r14 to r15-1} val[j] * x[col[j]]
    xorpd   %xmm0, %xmm0        # accumulator for y[i] = 0.0

    # Inner loop: for j = r14 to r15-1
    movq    %r14, %rax          # j = start

.Linner_loop:
    cmpq    %r15, %rax
    jge     .Linner_done

    # Load col[j]
    movq    (%rcx,%rax,8), %rbx
    # Load x[col[j]]
    movsd   (%r9,%rbx,8), %xmm1
    # Load val[j]
    movsd   (%r8,%rax,8), %xmm2
    # Multiply and add
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Linner_loop

.Linner_done:
    # Store y[i]
    movsd   %xmm0, (%r12,%r13,8)

    # Increment i
    incq    %r13
    cmpq    %rdi, %r13
    jge     .Ldone

    # Load next row pointers
    # r14 = rowptr[i] = rowptr[old_i+1] = old r15
    movq    %r15, %r14
    # r15 = rowptr[i+1]
    leaq    8(%rdx,%r13,8), %rax
    movq    (%rax), %r15

    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
