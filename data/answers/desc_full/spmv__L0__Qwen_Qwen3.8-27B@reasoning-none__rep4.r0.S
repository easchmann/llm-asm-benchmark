    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Argument registers (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rd10 = y

    # We will loop over rows i = 0 .. nrows-1
    # For each row, compute s = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
    # then y[i] = s.

    # Use registers:
    # %rax = i (current row index)
    # %rbx = rowptr[i] (start)
    # %r11 = rowptr[i+1] (end)
    # %r12 = current k in inner loop
    # %xmm0 = accumulator s

    # We need to be careful with clobbers. Let's use:
    # rax: i
    # rbx: start index (rowptr[i])
    # rcx: end index (rowptr[i+1]) -- but rcx is used for col argument initially, we'll save it
    # Actually, let's re-map:
    # 
    # Save the pointers we need:
    # rowptr in %rdx
    # col in %rcx
    # val in %r8
    # x in %r9
    # y in %rd10
    # nrows in %rdi
    # ncols in %rsi (we may not need ncols)

    # Let's use:
    # %rax = i
    # %rbx = start (rowptr[i])
    # %r11 = end (rowptr[i+1])
    # %r12 = k (inner loop counter)
    # %xmm0 = s

    # We need to load rowptr[i] and rowptr[i+1]. Since rowptr is long* (8 bytes each),
    # rowptr[i] is at rowptr + 8*i.

    # Initialize i = 0
    xorl %eax, %eax   # i = 0

.spmpv_outer:
    # Compare i with nrows
    cmpq %rdi, %rax
    jge .spmpv_done

    # Load rowptr[i] and rowptr[i+1]
    # rowptr is in %rdx
    # rowptr[i] is at [%rdx + %rax*8]
    # rowptr[i+1] is at [%rdx + (%rax+1)*8]
    
    movq (%rdx, %rax, 8), %rbx      # rbx = rowptr[i]
    movq (%rdx, %rax, 8) + 8, %r11   # This is wrong. Let me fix.
    
    # Actually:
    # rowptr[i] is at rowptr + i*8
    # rowptr[i+1] is at rowptr + (i+1)*8 = rowptr + i*8 + 8
    
    movq (%rdx, %rax, 8), %rbx
    movq (%rdx, %rax, 8) + 8(%rdx), %r11  # No, this is incorrect syntax
    
    # Let me redo this properly:
    # movq (%rdx, %rax, 8), %rbx
    # For rowptr[i+1], we can do:
    # leaq 8(%rdx), %rdx  -- no, that modifies rdx
    # Better: compute address
    # 
    # Actually, let's just do:
    #   movq (%rdx, %rax, 8), %rbx       # rbx = rowptr[i]
    #   movq 8(%rdx, %rax, 8), %r11      # r11 = rowptr[i+1]
    
    # Wait, I already started with wrong code. Let me restart the function body.

    .spmpv_done:
    ret

# Let me rewrite properly:

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rd10 = y

    # Save caller-saved registers if needed, but since we're using callee-saved sparingly
    # and this is a leaf-ish function (no calls), we just need to preserve what's required.
    # Per ABI, we must preserve: rbx, rbp, r12-r15. We're using rbx and r11, r12.
    # r11 and r12 are caller-saved, so no need to save. rbx is callee-saved, so save it.
    
    pushq %rbx
    
    # Initialize i = 0
    xorl %eax, %eax   # %eax = 0, i.e., i = 0 (lower 32 bits enough, sign extended if needed)

.spmpv_row_loop:
    # Compare i with nrows
    cmpq %rdi, %rax
    jge .spmpv_done

    # Load rowptr[i] and rowptr[i+1]
    # rowptr is in %rdx
    # rowptr[i] at [%rdx + %rax*8]
    # rowptr[i+1] at [%rdx + %rax*8 + 8]
    
    movq (%rdx, %rax, 8), %rbx        # %rbx = rowptr[i]
    movq 8(%rdx, %rax, 8), %r11       # %r11 = rowptr[i+1]
    
    # Initialize s = 0.0
    xorpd %xmm0, %xmm0               # %xmm0 = 0.0

    # If the row is empty (rowptr[i] == rowptr[i+1]), s remains 0
    cmpq %rbx, %r11
    je .spmpv_store_y

    # Inner loop: k from rowptr[i] to rowptr[i+1]-1
    movq %rbx, %r12                   # %r12 = k = rowptr[i]

.spmpv_inner_loop:
    # Load col[k]
    # col is in %rcx, col[k] at [%rcx + %r12*8]
    movq (%rcx, %r12, 8), %r13       # %r13 = col[k]
    
    # Load x[col[k]]
    # x is in %r9, x[col[k]] at [%r9 + %r13*8]
    movq %r13, %r14                   # %r14 = col[k] (just copy for clarity, or use directly)
    movsd (%r9, %r13, 8), %xmm1      # %xmm1 = x[col[k]]
    
    # Load val[k]
    # val is in %r8, val[k] at [%r8 + %r12*8]
    movsd (%r8, %r12, 8), %xmm2      # %xmm2 = val[k]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1                # %xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0                # %xmm0 += val[k] * x[col[k]]
    
    # Increment k
    incq %r12
    
    # Check if k < rowptr[i+1]
    cmpq %r11, %r12
    jl .spmpv_inner_loop               # Continue if k < rowptr[i+1] (signed comparison, but indices are non-negative)

.spmpv_store_y:
    # y[i] = s
    # y is in %rd10, y[i] at [%rd10 + %rax*8]
    movsd %xmm0, (%rd10, %rax, 8)
    
    # Increment i
    incq %rax
    
    jmp .spmpv_row_loop

.spmpv_done:
    popq %rbx
    ret

    .size spmv, .-spmv
