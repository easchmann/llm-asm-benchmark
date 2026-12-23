.globl spmv
.section .text
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y (7th argument, after return address on entry)
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp            # Align stack and reserve space if needed
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get y pointer from stack (7th arg, at caller's frame)
    mov 32(%rbp), %r10      # r10 = y (skip return addr, rbp, rsp adjustment, 5 saved regs = 48 bytes, but offset from rbp)
    
    # Actually, let's recalculate: when we enter spmv:
    # rsp points to return address
    # After "push %rbp": rsp points to saved rbp, return address is at 8(rsp)
    # After "sub $8, %rsp": rsp adjusted
    # After 5 pushes: rsp adjusted further
    # From rbp: return address at 8(rbp), y arg at 16(rbp)
    
    mov 16(%rbp), %r10      # r10 = y pointer
    
    # Handle edge case: if nrows <= 0, exit
    test %rdi, %rdi
    jle .exit
    
    # Initialize row counter
    xor %r11, %r11          # r11 = current row index (0)
    
.row_loop:
    # Check if we've processed all rows
    cmp %r11, %rdi
    jge .exit
    
    # Get row start and end indices
    mov (%rdx, %r11, 8), %r12       # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13      # r13 = rowptr[i+1]
    
    # Initialize accumulator for this row
    xorpd %xmm0, %xmm0              # y[i] = 0.0
    
    # Check if row is empty
    cmp %r12, %r13
    jle .empty_row
    
    # Process non-zeros in this row
    mov %r12, %r14                  # r14 = current position in col/val
    
.nnz_loop:
    cmp %r14, %r13
    jge .row_done
    
    # Get column index
    mov (%rcx, %r14, 8), %r15       # r15 = col[pos]
    
    # Get matrix value
    movsd (%r8, %r14, 8), %xmm1     # xmm1 = val[pos]
    
    # Get vector element x[col[pos]]
    movsd (%r9, %r15, 8), %xmm2     # xmm2 = x[col[pos]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1              # xmm1 = val[pos] * x[col[pos]]
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    # Move to next non-zero
    inc %r14
    jmp .nnz_loop
    
.row_done:
    # Store result in y[i]
    movsd %xmm0, (%r10, %r11, 8)    # y[i] = accumulator
    
.empty_row:
    # Move to next row
    inc %r11
    jmp .row_loop
    
.exit:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
