    .text
    .globl spmv
    .type spmv, @function

# System V x86-64 calling convention:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp] = y

    .p2align 4
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    # 8 pushes of callee-saved regs + rbp. Stack should be 16-byte aligned after these.
    # rsp is now aligned to 16 if it was aligned on entry (caller ensures 16-byte alignment).

    # Reload arguments from registers (they are still in caller-saved regs but we pushed r8/r9)
    # Actually, rdi, rsi, rdx, rcx are still intact. r8 and r9 were pushed, so let's reload from stack if needed,
    # but it's easier to just keep track:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val (pushed, so at [rbp-8])
    # r9 = x (pushed, so at [rbp-16])
    # y = [rbp-24]

    movq    8(%rbp), %r8       # val
    movq    16(%rbp), %r9      # x
    movq    24(%rbp), %r10     # y

    # rdi = nrows
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # r10 = y

    # If nrows is 0, just return (though problem says nrows >= 1)
    # Loop over rows: i = 0 to nrows-1
    # For each row i:
    #   start = rowptr[i]
    #   end = rowptr[i+1]
    #   y[i] = sum_{k=start}^{end-1} val[k] * x[col[k]]

    movq    $0, %r11           # r11 = i (row index)
    movq    %rdi, %r12         # r12 = nrows

    .Lrow_loop:
    # start = rowptr[i]
    movq    (%rdx,%r11,8), %r13    # r13 = rowptr[i]
    # end = rowptr[i+1]
    movq    8(%rdx,%r11,8), %r14    # r14 = rowptr[i+1]

    # Initialize accumulator for y[i] to 0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Loop over nonzeros in this row
    # k from r13 to r14-1
    # We'll process 4 at a time using SSE2

    movq    %r13, %r15           # r15 = k (current nonzero index)

    # Check if we can unroll 4 at a time
    # num = r14 - r13
    subq    %r13, %r14
    # r14 = num_nonzeros

    # Main loop: process 4 nonzeros at a time
    shrq    $2, %r14             # r14 = num_nonzeros / 4 (this destroys r14, we'll recompute)
    # Actually, let's not destroy r14. Let's use a different approach.
    movq    %r13, %r15           # r15 = k
    leaq    (%r13,%r14,1), %r13  # r13 = end (recompute: we saved end in r14, but we overwrote it)
    # Hmm, let me restructure.

    # Let's reload: r13 = start, and we need end.
    # I'll just do a simple loop without aggressive unrolling first, or do it carefully.

    # Let me redo the inner loop more carefully.
    movq    (%rdx,%r11,8), %r13       # r13 = start = rowptr[i]
    movq    8(%rdx,%r11,8), %r14      # r14 = end = rowptr[i+1]

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r13, %r15           # r15 = k

    # Process 4 at a time
    # Compute how many 4's we can process
    movq    %r14, %rax
    subq    %r15, %rax           # rax = num
    movq    %rax, %r12           # temporarily use r12 (we don't need nrows anymore in inner loop... but we do for outer)
    # Oops, r12 holds nrows. Let me use a different register.
    # Let me just do a simple loop for clarity and correctness.

    # Simple inner loop:
    .Linner_loop:
    cmpq    %r14, %r15
    je      .Linner_done
    # k = r15
    # cidx = col[k]
    movq    (%rcx,%r15,8), %r12    # r12 = col[k]
    # xval = x[cidx]
    movsd   (%r9,%r12,8), %xmm4    # xmm4 = x[cidx]
    # v = val[k]
    movsd   (%r8,%r15,8), %xmm5    # xmm5 = val[k]
    # acc += v * xval
    mulsd   %xmm4, %xmm5           # xmm5 = val[k] * x[col[k]]
    addsd   %xmm5, %xmm0           # xmm0 += product

    incq    %r15
    jmp     .Linner_loop
    .Linner_done:

    # y[i] = xmm0
    movsd   %xmm0, (%r10,%r11,8)

    # Next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

    # Done
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
