# x86-64 Linux, System V calling convention
# double dot(long n, const double *x, const double *y)
#
# System V ABI:
#   %rdi = n
#   %rsi = x (pointer)
#   %rdx = y (pointer)
#   Return value in %xmm0

.text
.globl dot
.type dot, @function

dot:
    # Save n in %rdi
    # Load pointers: %rsi = x, %rdx = y
    
    # Check if n == 0 (though problem says n >= 1, handle gracefully)
    test %rdi, %rdi
    je .Lzero

    # We'll use SSE2 for 8-byte (double) operations
    # Use a loop to accumulate the dot product
    
    # Initialize accumulator
    xorpd %xmm0, %xmm0  # Set accumulator to 0.0

    # Pointers: %rsi = x, %rdx = y, %rdi = n
    # Use a while loop
.Lloop:
    # Load x[i]
    movsd (%rsi), %xmm1
    # Load y[i]
    movsd (%rdx), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx
    
    # Decrement counter
    decq %rdi
    jne .Lloop

    ret

.Lzero:
    # Return 0.0
    xorpd %xmm0, %xmm0
    ret

.size dot, .-dot
