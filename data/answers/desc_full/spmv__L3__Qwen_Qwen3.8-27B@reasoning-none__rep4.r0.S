# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   %r10 = y  (passed via 7th arg, which in SysV is on stack? No: 7th arg is on stack)
#
# Wait, System V calling convention for x86-64:
#   rdi, rsi, rdx, rcx, r8, r9, then stack for 7th and beyond.
#
# The 7th argument (y) is on the stack at [%rsp] at function entry.

    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    # Align stack to 16 bytes (was already 16-aligned before push, after 7 pushes it's 16+7*8=72, not 16-aligned)
    # Actually, we pushed 7 registers, so %rsp is offset by 56 from original.
    # Let's just save y from stack before we do anything else.
    # At entry, %rsp points to 7th arg (y pointer).
    movq    (%rsp), %r10        # r10 = y (7th arg)
    # Now %rsp is still pointing to the y slot, but we've already loaded it.
    # We don't need to adjust rsp for the argument since we used it.

    # At this point:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

    # Check if nrows == 0 (though problem says at least 1, but be safe)
    testq   %rdi, %rdi
    jle     .Ldone

    # Main loop: for each row i from 0 to nrows-1
    # We'll use a loop counter in rax or similar.
    # Let's use:
    #   r12 = i (row index, starts at 0)
    #   r13 = rowptr[i]
    #   r14 = rowptr[i+1]
    #   r11 = inner loop index j (from rowptr[i] to rowptr[i+1]-1)
    #   y[i] is accumulated in xmm0

    movq    $0, %r12            # i = 0
    # Preload rowptr[i] and rowptr[i+1] for i=0
    movq    (%rdx), %r13        # rowptr[0]
    movq    8(%rdx), %r14       # rowptr[1]

    # x is in r9, val in r8, col in rcx, y in r10

.Lrow_loop:
    # Accumulate y[i] = sum_{j in row i} val[j] * x[col[j]]
    xorpd   %xmm0, %xmm0        # accumulator for y[i] = 0.0

    # Inner loop: for j = rowptr[i] to rowptr[i+1]-1
    movq    %r13, %r11          # j = start of row i

.Linner_loop:
    cmpq    %r14, %r11
    je      .Linner_done

    # Load col index: col[j]
    movq    (%rcx,%r11,8), %rax
    # Load x[col[j]]
    movq    (%r9,%rax,8), %rbx  # Wait, x is double array, so index * 8 bytes
    movsd   (%r9,%rax,8), %xmm1 # x[col[j]]
    # Load val[j]
    movsd   (%r8,%r11,8), %xmm2 # val[j]
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0

    incq    %r11
    jmp     .Linner_loop

.Linner_done:
    # Store y[i] = accumulator
    movsd   %xmm0, (%r10,%r12,8)

    # Increment i
    incq    %r12
    cmpq    %rdi, %r12
    jge     .Ldone

    # Load next row pointers
    # rowptr[i] is at rowptr + i*8, which is rdx + r12*8
    # But we already have r13 = rowptr[old_i], r14 = rowptr[old_i+1]
    # New row: r13 = rowptr[i], r14 = rowptr[i+1]
    # Since i was incremented, old r14 = rowptr[old_i+1] = rowptr[new_i]
    # So r13 = r14 (old), r14 = rowptr[new_i+1]
    movq    %r14, %r13
    # Load rowptr[i+1] where i is the new value
    # rowptr + (r12+1)*8 = rdx + r12*8 + 8
    movq    8(%rdx,%r12,8), %r14

    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
