    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64):
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   %rdx = y (const double *)
    # Return value in %xmm0

    # Save arguments
    movq    %rdi, %rax         # n
    movq    %rsi, %r8          # x pointer
    movq    %rdx, %r9          # y pointer

    # Initialize accumulator to zero
    xorps   %xmm0, %xmm0

    # Check if n >= 2 for vector loop
    cmpq    $2, %rax
    jl      .Lremainder

    # Process 2 doubles at a time using SSE2 128-bit operations
    # Calculate number of 2-double chunks
    movq    %rax, %rcx
    shrq    $1, %rcx           # rcx = n / 2

.Lvector_loop:
    # Load 2 doubles from x
    movlpd  (%r8), %xmm1
    # Load 2 doubles from y
    movlpd  (%r9), %xmm2
    # Multiply element-wise
    mulpd   %xmm1, %xmm2
    # Add to accumulator
    addpd   %xmm2, %xmm0
    
    # Advance pointers by 16 bytes
    addq    $16, %r8
    addq    $16, %r9
    
    # Decrement counter and loop
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining element if n is odd
    # Check if there's one more element to process
    testq   %rax, %rax
    jz      .Ldone
    # If n was odd, we have 1 element remaining
    # Since we processed n/2 chunks of 2, if n is odd, 1 remains
    # Check if n % 2 == 1
    movq    %rdi, %rcx
    andl    $1, %ecx
    testl   %ecx, %ecx
    jz      .Ldone

    # Process single remaining element
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

.Ldone:
    # The result of addpd/addsd accumulates in both halves of xmm0
    # We need to sum the two halves to get the final scalar result
    # For the remainder case with addsd, only the low half was updated,
    # but the high half still has its accumulated sum.
    # Let's handle this properly.
    
    # Actually, let's reconsider. The issue is that when we use addpd,
    # we're adding both halves to both halves of the accumulator.
    # So at the end, %xmm0 contains [sum_lo, sum_hi] where sum_lo is
    # the sum of all x[even]*y[even] and sum_hi is the sum of all x[odd]*y[odd].
    # We need to add these together.
    
    # But if n is odd, the last element was added with addsd to the low half only.
    # So sum_lo includes the last element, and sum_hi does not.
    # We still need to add sum_lo + sum_hi.
    
    # Pack the two halves: add the upper 64 bits to the lower 64 bits
    # Use unpcklpd or shufpd to get both values, then add them.
    
    # Method: get the high half and add it to the low half
    # Use shufpd to copy the high half to the low, then add
    
    # Move high half to a temporary register
    movhpd  %xmm0, %xmm1      # xmm1 gets the high 64 bits of xmm0
    addsd   %xmm1, %xmm0      # Add to low half of xmm0
    
    ret

    .size dot, .-dot
