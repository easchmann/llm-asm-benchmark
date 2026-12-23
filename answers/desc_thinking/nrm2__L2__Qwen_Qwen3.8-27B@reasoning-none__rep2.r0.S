	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # Parameters:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # Return value in %xmm0

    # Check if n <= 0 (though problem says n >= 1, handle edge case)
    testq %rdi, %rdi
    jle .Ldone

    # We need to compute sum of squares.
    # Use SSE2 for scalar operations, or AVX/AVX2 for vectorized.
    # Let's use a simple loop with SSE2 for portability, but we can try to vectorize.
    # For simplicity and correctness, let's use a scalar loop first,
    # but the problem allows SSE2/AVX/AVX2. Let's use SSE2 vectorization.
    
    # Strategy: 
    # 1. Vectorize the main loop for n >= 4 (process 4 doubles at a time with SSE2)
    # 2. Handle remainder with scalar operations
    # 3. sqrt at the end

    # Save registers we'll clobber
    pushq %rbp
    pushq %rbx
    pushq %rcx
    pushq %rdx
    
    # %rdi = n, %rsi = x
    movq %rdi, %rbx  # n
    movq %rsi, %rcx  # x pointer
    
    # We'll accumulate in %xmm0 as the sum of squares
    # Actually, let's use multiple accumulators for vectorization
    # For SSE2: we can use 4 accumulators
    pxor %xmm0, %xmm0  # acc0
    pxor %xmm1, %xmm1  # acc1
    pxor %xmm2, %xmm2  # acc2
    pxor %xmm3, %xmm3  # acc3
    
    # Move to vectorized loop if n >= 4
    cmpq $4, %rbx
    jl .Lscalar_loop
    
.Lvec_loop:
    # Load 4 doubles
    movsd (%rcx), %xmm4
    movsd 8(%rcx), %xmm5
    movsd 16(%rcx), %xmm6
    movsd 24(%rcx), %xmm7
    
    # Square each
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    mulsd %xmm7, %xmm7
    
    # Add to accumulators
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm2
    addsd %xmm7, %xmm3
    
    addq $32, %rcx
    subq $4, %rbx
    cmpq $4, %rbx
    jge .Lvec_loop
    
    # Now handle remaining elements (0 to 3)
.Lscalar_loop:
    testq %rbx, %rbx
    jle .Lsum_accs
    
    # Process remaining elements one by one
.Lscalar_iter:
    movsd (%rcx), %xmm4
    mulsd %xmm4, %xmm4
    
    # Add to appropriate accumulator based on how many remain
    # Actually, let's just keep a single scalar accumulator for the tail
    # But we already have 4 accumulators. Let's just add to xmm0 for simplicity
    # Wait, we need to be careful. Let's just add all remaining to xmm0
    addsd %xmm4, %xmm0
    
    addq $8, %rcx
    subq $1, %rbx
    jne .Lscalar_iter
    
.Lsum_accs:
    # Sum up the 4 accumulators
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    
    # Now compute sqrt
    sqrtsd %xmm0, %xmm0
    
.Ldone:
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rbp
    ret
    
	.size nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
