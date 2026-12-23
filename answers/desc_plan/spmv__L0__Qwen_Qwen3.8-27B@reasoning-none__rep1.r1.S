    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %rbp

    # Save y pointer to a callee-saved register
    # On entry, arguments are:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+40] = y (after the pushes above, rsp has moved by 40 bytes)
    # Wait, let's recalculate. We pushed 5 registers (40 bytes).
    # So original rsp is at rsp + 40.
    # The 7th argument (y) is at [orig_rsp + 8] = [rsp + 40 + 8] = [rsp + 48]
    
    movq  48(%rsp), %rbp      # %rbp = y

    # Initialize loop counter
    xorl  %ebx, %ebx          # i = 0

    # Check if nrows is 0 (though problem says >= 1)
    cmpq  $0, %rdi
    jle   .Ldone

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    leaq  (%rdx,%rbx,8), %r12
    movq  (%r12), %r13        # k_start = rowptr[i]
    movq  8(%r12), %r14       # k_end   = rowptr[i+1]
    
    # If k_start == k_end, row is empty, store 0.0 to y[i]
    cmpq  %r13, %r14
    je    .Lstore_zero

    # Set up pointers for col and val
    leaq  (%rcx,%r13,8), %r12 # %r12 = &col[k_start]
    leaq  (%r8,%r13,8), %r13  # %r13 = &val[k_start]
    
    # Initialize sum to 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # Inner loop: accumulate sum
    # We use scalar operations for simplicity and correctness
    # k goes from k_start to k_end - 1
    # Current k is in %r14? No, %r14 is k_end.
    # Let's use a counter. Or just compare pointer to end.
    
    leaq  (%r13,%r14,8), %r14 # %r14 = &val[k_end] (end pointer for val)
    # Actually, let's just loop while current pointer < end pointer
    
    # Let's restructure:
    # %r12 = col_ptr (starts at col[k_start])
    # %r13 = val_ptr (starts at val[k_start])
    # %r14 = val_end_ptr (val[k_end])
    
    # Wait, I overwrote %r14. Let's use a different register or recalculate.
    # Let's use %rax as the loop counter for k, or just compare pointers.
    
    # Let's save k_end in a register we don't clobber easily.
    # We have %r12 (col_ptr), %r13 (val_ptr).
    # We need to know when to stop.
    # Let's compute the number of elements: nnz = k_end - k_start
    # But we already checked k_start != k_end.
    
    # Let's use a simple loop with a counter.
    movq  %r14, %rax          # %rax = k_end
    subq  %r13, %rax          # This is wrong, %r13 is now a pointer.
    
    # Let's restart the inner loop setup carefully.
    
    # %r13 was k_start (index).
    # %r14 was k_end (index).
    # We need pointers:
    # col_ptr = col + k_start
    # val_ptr = val + k_start
    # val_end_ptr = val + k_end
    
    # Let's re-read rowptr.
    # %r12 currently holds &rowptr[i] from previous code? No, I used it for k_start.
    # Let's clean up registers.
    
    # Start over with the inner loop logic.
    # %rbx = i
    # %r12 = &rowptr[i] (from leaq above, but I used it for k_start next)
    
    # Let's use:
    # %r12 = col_ptr
    # %r13 = val_ptr
    # %r14 = val_end_ptr
    # %rax = temporary
    
    # Reload k_start and k_end to be safe
    movq  (%rdx,%rbx,8), %rax       # k_start
    movq  8(%rdx,%rbx,8), %r14      # k_end
    
    # If k_start == k_end, handled above.
    
    leaq  (%rcx,%rax,8), %r12       # col_ptr
    leaq  (%r8,%rax,8), %r13        # val_ptr
    leaq  (%r8,%r14,8), %r14        # val_end_ptr
    
    vxorpd %xmm0, %xmm0, %xmm0      # sum = 0.0

.Linner_loop:
    # Check if we are done
    cmpq  %r13, %r14
    je    .Linner_done
    
    # Load col index
    movq  (%r12), %rax              # col[k]
    
    # Load x[col[k]]
    leaq  (%r9,%rax,8), %rax
    movsd (%rax), %xmm1
    
    # Load val[k]
    movsd (%r13), %xmm2
    
    # Multiply
    vmulsd %xmm1, %xmm2, %xmm2
    
    # Add to sum
    vaddsd %xmm0, %xmm2, %xmm0
    
    # Advance pointers
    addq  $8, %r12
    addq  $8, %r13
    
    jmp   .Linner_loop

.Linner_done:
    # Store result to y[i]
    movsd %xmm0, (%rbp,%rbx,8)
    
    # Next row
    incq  %rbx
    cmpq  %rbx, %rdi
    jl    .Louter
    jmp   .Ldone

.Lstore_zero:
    movsd  %xmm0, (%rbp,%rbx,8)  # Need to make sure xmm0 is 0
    # But xmm0 might not be 0 here.
    vxorpd %xmm0, %xmm0, %xmm0
    movsd  %xmm0, (%rbp,%rbx,8)
    
    incq  %rbx
    cmpq  %rbx, %rdi
    jl    .Louter
    jmp   .Ldone

.Ldone:
    vzeroupper
    popq  %rbp
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size spmv, .-spmv
