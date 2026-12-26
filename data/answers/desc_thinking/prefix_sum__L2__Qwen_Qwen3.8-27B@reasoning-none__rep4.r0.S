.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # rdi = n (long)
    # rsi = a (const long*)
    # rdx = out (long*)
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Set up pointers and counter
    movq %rsi, %r12      # r12 = a pointer
    movq %rdx, %r13      # r13 = out pointer
    movq %rdi, %r14      # r14 = n
    movq $0, %r15        # r15 = current prefix sum
    
    # Check if n is large enough for vectorized processing
    # We'll process 2 elements at a time using SSE2 for efficiency,
    # but for a simple and correct implementation, let's do a scalar loop
    # with some optimization. Actually, let's use a simple scalar approach
    # that's clean and correct.
    
    # For the prefix sum, each element depends on the previous, so it's inherently
    # sequential. However, we can still optimize by reading a, computing sum, writing out.
    
    # Scalar loop:
    # for i = 0 to n-1:
    #   r15 += a[i]
    #   out[i] = r15
    
    testq %r14, %r14
    jle .done
    
    # Use a simple loop
.loop:
    movq (%r12), %rax
    addq %rax, %r15
    movq %r15, (%r13)
    addq $8, %r12
    addq $8, %r13
    decq %r14
    jne .loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
