    .text
    .globl spmv
    .type spmv, @function
    .align 16
spmv:
    # System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Set up frame pointer (optional but good practice)
    mov rbp, rsp

    # Load arguments into registers
    mov r12, rdi      # r12 = nrows
    mov r13, rsi      # r13 = ncols
    mov r14, rdx      # r14 = rowptr
    mov r15, rcx      # r15 = col
    mov rcx, r8       # rcx = val (reuse, we'll reload as needed)
    mov rdx, r9       # rdx = x
    mov r8, [rsp+48]  # r8 = y (rsp has changed after pushes: 6 pushes = 48 bytes)
    # Wait, let me recalculate. After 6 pushes, rsp is original_rsp - 48.
    # The arguments were on the stack at original_rsp+8 (first vararg) but here
    # the 7th arg (y) is at original_rsp+8. After 6 pushes, that's at rsp+48+8 = rsp+56?
    # Let me be careful. 
    # Before any pushes, rsp points to the return address.
    # Arguments: rdi, rsi, rdx, rcx, r8, r9 are in registers.
    # The 7th argument (y) is on the stack at [rsp+8] (just above return address).
    # After 6 pushes, rsp has decreased by 48. So the 7th arg is now at [rsp+48+8] = [rsp+56].
    # Actually, the return address was at [rsp]. After 6 pushes, the return address is at [rsp+48].
    # The 7th arg was at [rsp_old + 8] = [rsp_new + 48 + 8] = [rsp_new + 56].
    
    # Let me redo this more carefully. I'll use a different approach - just save y's pointer early.

    # Actually, let me restart the argument loading more carefully.

    # Let me just use the registers directly. I'll reload y from stack properly.
    
    # After 6 pushes, the stack layout from rsp:
    # [rsp+0] = r15 (col)
    # [rsp+8] = r14 (rowptr)  
    # [rsp+16] = r13 (ncols)
    # [rsp+24] = r12 (nrows)
    # [rsp+32] = rbx
    # [rsp+40] = rbp
    # [rsp+48] = return address
    # [rsp+56] = y (7th argument)

    # I already saved to registers above but let me fix the y load.
    # Actually the code above had an error. Let me rewrite cleanly.

    # Let me restart with correct register allocation:
    # r12 = nrows
    # r13 = ncols (actually we don't really need ncols for the computation, only for bounds)
    # r14 = rowptr
    # r15 = col
    # rbx = val
    # r11 = x (scratch)
    # r10 = y (scratch)
    # r13 can be used for i loop
    # r12 for nrows
    
    # Hmm, let me be more systematic. Let me rewrite.

    # Clean start after pushes:
    # rsp points to where we pushed r15.
    # Let me just reload from the saved values.

    # Actually, I already moved values into registers before loading y.
    # Let me just fix the y pointer load.

    # The 7th arg is at [rsp+56] after 6 pushes.
    # But wait - I already did "mov r8, [rsp+48]" which is wrong.
    # Let me just recompute: I need to load y correctly.

    # Let me use a fresh approach. I'll just re-read the arguments from the original register values.
    # Actually the moves I did were:
    # r12 = rdi (nrows) ✓
    # r13 = rsi (ncols) ✓ 
    # r14 = rdx (rowptr) ✓
    # r15 = rcx (col) ✓
    # rcx = r8 (val) - but I'll use rbx instead
    # rdx = r9 (x) - I'll use r11 instead
    
    # Let me just fix things. I'll use:
    # r12 = nrows
    # r14 = rowptr
    # r15 = col
    # rbx = val
    # r11 = x
    # r10 = y

    # Reload properly:
    mov rbx, r8       # rbx = val
    mov r11, r9       # r11 = x
    mov r10, [rsp+56] # r10 = y

    # Main loop over rows
    xor r13d, r13d    # r13 = i = 0 (row index)

.Lrow_loop:
    # Check if i >= nrows
    cmp r13, r12
    jge .Ldone

    # Load rowptr[i] and rowptr[i+1]
    mov rax, [r14 + r13*8]       # rax = rowptr[i]
    mov rcx, [r14 + r13*8 + 8]   # rcx = rowptr[i+1]

    # If row is empty, y[i] = 0.0
    cmp rax, rcx
    je .Lstore_zero

    # Inner loop: sum val[k] * x[col[k]] for k in [rowptr[i], rowptr[i+1])
    # rax = current k, rcx = end
    xorps xmm0, xmm0             # xmm0 = accumulator (sum)

.Linner_loop:
    # Load column index
    mov rdx, [r15 + rax*8]       # rdx = col[k]

    # Load x[col[k]]
    movsd xmm1, [r11 + rdx*8]    # xmm1 = x[col[k]]

    # Load val[k]
    movsd xmm2, [rbx + rax*8]    # xmm2 = val[k]

    # Multiply and add
    mulsd xmm1, xmm2             # xmm1 = val[k] * x[col[k]]
    addsd xmm0, xmm1             # xmm0 += val[k] * x[col[k]]

    # Next k
    inc rax
    cmp rax, rcx
    jl .Linner_loop

    # Store result
    movsd [r10 + r13*8], xmm0

    # Next row
    inc r13
    jmp .Lrow_loop

.Lstore_zero:
    # Store 0.0 to y[i]
    xorps xmm0, xmm0
    movsd [r10 + r13*8], xmm0

    # Next row
    inc r13
    jmp .Lrow_loop

.Ldone:
    # Restore registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp

    # Wait, I need to restore in reverse order. I pushed: rbp, rbx, r12, r13, r14, r15
    # So I should pop: r15, r14, r13, r12, rbx, rbp
    # That's what I have. Good.

    ret

    .size spmv, .-spmv
