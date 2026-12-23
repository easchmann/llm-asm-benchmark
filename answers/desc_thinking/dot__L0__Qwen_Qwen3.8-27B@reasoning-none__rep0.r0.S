# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# double dot(long n, const double *x, const double *y)
#
# Arguments (System V):
#   rdi = n
#   rsi = x (pointer)
#   rdx = y (pointer)
#
# Return value:
#   xmm0 = result (double)

.section .text
.globl dot
.type dot, @function

dot:
    # Save the input registers we will modify
    # rdi = n
    # rsi = x
    # rdx = y
    
    # Check if n <= 0, though the problem says n >= 1
    cmp rdi, 1
    jb .Lend  # if n < 1, return 0.0
    
    # We'll process elements using SSE2/AVX2 instructions.
    # Let's use a simple loop that processes one element at a time using SSE2.
    # Actually, let's use a more efficient approach with vectorization.
    
    # For simplicity and correctness, let's do a scalar-like loop with SSE2.
    # We'll accumulate in xmm0.
    
    movq rdi, %rcx  # rcx = n (counter)
    xorps %xmm0, %xmm0  # xmm0 = 0.0 (accumulator)
    
    .Lloop:
        # Load x[i] and y[i]
        movsd (%rsi), %xmm1  # xmm1 = x[i]
        movsd (%rdx), %xmm2  # xmm2 = y[i]
        mulsd %xmm2, %xmm1   # xmm1 = x[i] * y[i]
        addsd %xmm1, %xmm0   # xmm0 += xmm1
        
        # Increment pointers
        addq $8, %rsi
        addq $8, %rdx
        
        # Decrement counter
        decq %rcx
        jnz .Lloop
    
.Lend:
    # Return value is in xmm0
    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
