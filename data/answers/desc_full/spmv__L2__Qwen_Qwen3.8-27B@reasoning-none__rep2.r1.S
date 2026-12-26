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
#   [rsp] = y

spmv:
    # Save the stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12

    # Arguments:
    # rdi = nrows
    # rsi = ncols (not directly used)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y is at [rsp+40] after the pushes above? Let's trace:
    # On entry, y is at [rsp]
    # After push %rbp: rsp -= 8, y is at [rsp+8]
    # After push %r15: rsp -= 8, y is at [rsp+16]
    # After push %r14: rsp -= 8, y is at [rsp+24]
    # After push %r13: rsp -= 8, y is at [rsp+32]
    # After push %r12: rsp -= 8, y is at [rsp+40]
    # So y is at [rbp-40]? Let's check: rbp points to the saved old rbp.
    # rbp = rsp after "movq %rsp, %rbp" (which was after pushing rbp)
    # So [rbp] = old rbp
    # [rbp-8] = r15
    # [rbp-16] = r14
    # [rbp-24] = r13
    # [rbp-32] = r12
    # [rbp-40] = y
    
    # Let's verify stack alignment. We pushed rbp (8 bytes) and 4 callee-saved regs (32 bytes), total 40 bytes.
    # 40 is not a multiple of 16. So the stack is misaligned.
    # The System V ABI requires 16-byte alignment at the point of a call instruction.
    # Since we don't make any calls, we just need to be careful if we use stack-relative addressing that expects alignment for SSE loads (movaps), but we use movsd (misaligned OK) so it's fine.
    # However, it's good practice to maintain alignment. Let's add a push to align.
    # Current offset from entry rsp: 8 (rbp) + 32 (regs) = 40.
    # To align to 16, we need to push one more 8-byte value to make it 48? No, 48 is not multiple of 16 either (48/16=3).
    # Entry rsp is 16-byte aligned.
    # After push rbp: rsp = entry_rsp - 8 (misaligned)
    # After 4 pushes: rsp = entry_rsp - 8 - 32 = entry_rsp - 40 (misaligned)
    # If we push one more register (say rbx or just a dummy), rsp = entry_rsp - 48. 48 % 16 = 0. Aligned!
    
    # Let's push rbx to save it and align the stack.
    pushq   %rbx

    # Now y is at [rbp-48]
    movq    -48(%rbp), %r10    # r10 = y pointer

    # Registers:
    # rdi = nrows
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    # r11 = row index i
    # r12 = start index (rowptr[i])
    # r13 = end index (rowptr[i+1])
    # r14 = current nonzero index k
    # r15 = temp

    # Outer loop: i = 0 to nrows-1
    xorl    %r11d, %r11d       # i = 0
    movq    %rdi, %r12         # temporary use r12 for nrows? No, r12 is used for start index.
    # Let's use r15 for nrows in the loop? No, r15 is for k.
    # Let's just use rdi directly for comparison, or copy to a callee-saved reg we saved.
    # We saved rbx. Let's use rbx for nrows.
    movq    %rdi, %rbx         # rbx = nrows

    .Lrow_loop:
    # load start and end
    movq    (%rdx,%r11,8), %r12    # r12 = start = rowptr[i]
    movq    8(%rdx,%r11,8), %r13   # r13 = end = rowptr[i+1]

    # Accumulator for y[i]
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Inner loop over nonzeros k = r12 to r13-1
    movq    %r12, %r14         # r14 = k

    .Linner_loop:
    cmpq    %r13, %r14
    je      .Linner_done

    # Load column index
    movq    (%rcx,%r14,8), %r15    # r15 = col[k]
    
    # Load x[col[k]]
    movsd   (%r9,%r15,8), %xmm4    # xmm4 = x[col[k]]
    
    # Load val[k]
    movsd   (%r8,%r14,8), %xmm5    # xmm5 = val[k]
    
    # Multiply
    mulsd   %xmm4, %xmm5           # xmm5 = val[k] * x[col[k]]
    
    # Add to accumulator
    addsd   %xmm5, %xmm0           # xmm0 += product

    incq    %r14
    jmp     .Linner_loop

    .Linner_done:

    # Store y[i]
    movsd   %xmm0, (%r10,%r11,8)

    # Next row
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lrow_loop

    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
