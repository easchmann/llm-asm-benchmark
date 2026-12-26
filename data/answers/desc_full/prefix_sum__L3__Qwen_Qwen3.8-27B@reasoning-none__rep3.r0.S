.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a (input array)
    # %rdx = out (output array)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %r14    # n
    movq %rsi, %r12    # a
    movq %rdx, %r13    # out
    
    # We'll use a running sum in %rax
    # and process elements in a loop.
    # For better performance, we can use SSE/AVX but prefix sum
    # is inherently sequential. Let's do a simple loop with scalar operations.
    
    # Initialize running sum to 0
    xorq %rax, %rax
    
    # Pointers: we'll use %rcx to track how many elements processed
    xorq %rcx, %rcx
    
.Lloop:
    # Load a[%rcx]
    movq (%r12,%rcx,8), %rdx
    
    # Add to running sum
    addq %rdx, %rax
    
    # Store to out[%rcx]
    movq %rax, (%r13,%rcx,8)
    
    # Increment counter
    incq %rcx
    
    # Compare with n
    cmpq %rcx, %r14
    jl .Lloop
    
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret

.size prefix_sum, .-prefix_sum
