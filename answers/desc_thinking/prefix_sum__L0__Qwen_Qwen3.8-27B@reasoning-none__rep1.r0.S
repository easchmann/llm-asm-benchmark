	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = out
    
    # Check if n <= 0 (though problem says n >= 1)
    testq %rdi, %rdi
    jle .Lend

    # Setup registers
    # %rbx = a
    # %rcx = out
    # %rdi = n (we'll use it as counter or loop bound)
    
    movq %rsi, %rbx   # a
    movq %rdx, %rcx   # out
    
    # We'll use a simple scalar loop for clarity and correctness.
    # %r12 = index (i)
    # %r14 = running sum s
    
    xorq %r12, %r12   # i = 0
    xorq %r14, %r14   # s = 0
    
.Lloop:
    # Load a[i]
    movq (%rbx,%r12,8), %rax
    
    # s += a[i]
    addq %rax, %r14
    
    # out[i] = s
    movq %r14, (%rcx,%r12,8)
    
    # i++
    incq %r12
    
    # Check i < n
    cmpq %rdi, %r12
    jl .Lloop
    
.Lend:
    ret

	.size prefix_sum, .-prefix_sum
