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
    # Check if n <= 0, though the problem says n >= 1
    cmpq $0, %rdi
    jle .Lend  # if n <= 0, return 0.0
    
    # We'll process elements using a loop.
    # Accumulate in xmm0.
    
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
        decq %rdi
        jnz .Lloop
    
.Lend:
    # Return value is in xmm0
    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
