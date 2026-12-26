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
    # The result of addpd accumulates in both halves of xmm0
    # We need to sum the two halves to get the final scalar result
    # For the remainder case with addsd, only the low half was updated,
    # but the high half still has its accumulated sum.
    
    # Move high half to a temporary register
    # We need to extract the high 64 bits from xmm0
    # Use shufpd to swap, or use movhpd
    # movhpd with register operand: movhpd %xmm0, %xmm1 - this is invalid
    # Instead, use shufpd to rearrange
    
    # Actually, let's use a different approach:
    # Store xmm0 to stack, load high double, add
    # Or use: 
    #   movhpd %xmm0, %xmm1  -- this doesn't work in AT&T for xmm->xmm
    #   
    # Let me use: shufpd to get the high half into a position, then add
    # 
    # Alternative: Use ucomisd or just add the two halves
    # 
    # Correct approach: 
    #   movapd %xmm0, %xmm1    # copy xmm0 to xmm1
    #   shufpd $0x1, %xmm1, %xmm1  # swap halves of xmm1
    #   addsd %xmm1, %xmm0     # this only adds low halves... no
    #
    # Actually, simpler: just add the two double values in xmm0
    # Store to memory and load, or use:
    #   movhpd %xmm0, 0(%rsp)  # not ideal
    #
    # Best approach for SSE2: 
    # The high half is at bits 63:0 of the upper part.
    # We can use: 
    #   shufpd $0x1, %xmm0, %xmm1  # xmm1 = [high, low] from xmm0
    #   addsd %xmm1, %xmm0          # adds low of xmm1 (which is original low) to low of xmm0
    # That's not right either.
    #
    # Let me think clearly:
    # xmm0 contains [lo_sum, hi_sum] (low 64 bits = lo_sum, high 64 bits = hi_sum)
    # We want lo_sum + hi_sum in the low 64 bits of xmm0.
    # 
    # Step 1: Get hi_sum into a register.
    #   movhpd %xmm0, %xmm1 is not valid AT&T syntax for this.
    #   
    # Valid approach:
    #   movapd %xmm0, %xmm1     # xmm1 = [lo_sum, hi_sum]
    #   shufpd $0x1, %xmm1, %xmm1  # xmm1 = [hi_sum, lo_sum]
    #   addsd %xmm1, %xmm0      # xmm0_lo = lo_sum + hi_sum (since addsd uses low halves)
    #                           # Wait, addsd %xmm1, %xmm0 adds xmm1[0] to xmm0[0]
    #                           # xmm1[0] after shufpd $0x1 is hi_sum
    #                           # So xmm0_lo = lo_sum + hi_sum. Correct!
    
    movapd  %xmm0, %xmm1        # xmm1 = [lo_sum, hi_sum]
    shufpd  $0x1, %xmm1, %xmm1  # xmm1 = [hi_sum, lo_sum]
    addsd   %xmm1, %xmm0        # xmm0_lo = lo_sum + hi_sum
    
    ret

    .size dot, .-dot
