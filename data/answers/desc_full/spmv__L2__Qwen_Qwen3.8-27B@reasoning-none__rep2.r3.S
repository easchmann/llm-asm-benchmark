    .text
    .globl spmv
    .type spmv, @function
    .p2align 4

# System V x86-64 calling convention:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp] = y (passed on stack since there are 7 args)

spmv:
    # Save registers we will clobber
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # At entry, [rsp] on the original stack pointed to y.
    # After pushing rbp (8 bytes) + 7 registers (56 bytes) = 64 bytes,
    # the original [rsp] is now at [rsp+64]
    # But wait: we pushed rbp first, so the sequence is:
    # push rbp -> rsp -= 8, [rsp] = old rbp
    # push r15 -> rsp -= 8
    # push r14 -> rsp -= 8
    # push r13 -> rsp -= 8
    # push r12 -> rsp -= 8
    # push r11 -> rsp -= 8
    # push r10 -> rsp -= 8
    # push rbx  -> rsp -= 8
    # Total pushed: 8 registers * 8 = 64 bytes
    # So y is at [rsp+64]
    
    movq    64(%rsp), %r10        # r10 = y pointer

    # Registers:
    # rbx = nrows
    # r11 = row index i
    # r12 = start index (rowptr[i])
    # r13 = end index (rowptr[i+1])
    # r14 = current nonzero index k
    # r15 = temp / column index
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    # rbx = nrows

    movq    %rdi, %rbx            # rbx = nrows

    # Outer loop: i = 0 to nrows-1
    xorl    %r11d, %r11d          # i = 0

    .Lrow_loop:
    # Load start and end pointers for row i
    movq    (%rdx,%r11,8), %r12   # r12 = start = rowptr[i]
    movq    8(%rdx,%r11,8), %r13  # r13 = end = rowptr[i+1]

    # Accumulator for y[i]
    xorpd   %xmm0, %xmm0

    # Inner loop over nonzeros k = r12 to r13-1
    movq    %r12, %r14            # r14 = k

    .Linner_loop:
    cmpq    %r13, %r14
    jge     .Linner_done

    # Load column index
    movq    (%rcx,%r14,8), %r15   # r15 = col[k]
    
    # Load x[col[k]]
    movsd   (%r9,%r15,8), %xmm1   # xmm1 = x[col[k]]
    
    # Load val[k]
    movsd   (%r8,%r14,8), %xmm2   # xmm2 = val[k]
    
    # Multiply: xmm2 = val[k] * x[col[k]]
    mulsd   %xmm1, %xmm2
    
    # Add to accumulator: xmm0 += product
    addsd   %xmm2, %xmm0

    incq    %r14
    jmp     .Linner_loop

    .Linner_done:

    # Store y[i]
    movsd   %xmm0, (%r10,%r11,8)

    # Next row
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lrow_loop

    # Epilogue: restore registers and return
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
