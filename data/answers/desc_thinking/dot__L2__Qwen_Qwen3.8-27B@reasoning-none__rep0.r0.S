# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function: double dot(long n, const double *x, const double *y)
# Compute dot product: sum over i of x[i] * y[i]

.text
.globl dot
.type dot, @function

dot:
    # System V calling convention for x86-64:
    # rdi = n (long, 64-bit integer)
    # rsi = x (pointer to first vector)
    # rdx = y (pointer to second vector)
    # Return value in xmm0 (double)
    
    # We'll use a simple loop with SSE2 for scalar double operations.
    # This is safe and correct, though not maximally optimized.
    
    # Save callee-saved registers we might use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Set up:
    # %rdx = y pointer
    # %rsi = x pointer  
    # %rdi = n
    
    # Use %r12 as index counter (0 to n-1)
    # %r13 for n (save it)
    movq %rdi, %r13
    
    # Initialize sum to 0.0 in %xmm0
    xorps %xmm0, %xmm0
    
    testq %r13, %r13
    je 1f
    
    # Main loop
    # We process one element at a time for simplicity and correctness
    # Each element is 8 bytes (double)
    
2:
    # Load x[r12] and y[r12]
    # x is at %rsi + r12*8
    # y is at %rdx + r12*8
    
    # Use scale-by-8 addressing
    movq %r12, %rax
    shlq $3, %rax  # rax = r12 * 8
    
    # Load x element
    movq %rsi, %rbx
    addq %rax, %rbx
    movsd (%rbx), %xmm1
    
    # Load y element
    movq %rdx, %r14
    addq %rax, %r14
    movsd (%r14), %xmm2
    
    # Multiply
    mulsd %xmm2, %xmm1
    
    # Add to sum
    addsd %xmm1, %xmm0
    
    # Increment index
    incq %r12
    
    # Check if done
    cmpq %r12, %r13
    jl 2b
    
1:
    # Clean up
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    # Result is in %xmm0
    ret

.size dot, .-dot
