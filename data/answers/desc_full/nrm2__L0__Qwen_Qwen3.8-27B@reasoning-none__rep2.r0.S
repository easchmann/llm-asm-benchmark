    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # System V calling convention:
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    # Return value in %xmm0

    # Load n and check if it's 0 (though problem says n >= 1, let's handle it anyway)
    mov %rdi, %rcx        # rcx = n (loop counter)
    mov %rsi, %rdi        # rdi = pointer to x (we'll use rsi for pointer, but let's use rsi)
    # Actually, let's use %rsi as the pointer and %rcx as the counter
    mov %rsi, %rdx        # rdx = pointer to current x[i]

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0    # xmm0 = 0.0

    # We'll use a loop. Let's do scalar SSE2 for simplicity, or we can try to unroll/vectorize.
    # Let's do a simple loop with SSE2 scalar operations first, then optimize if needed.
    
    # Actually, let's try to vectorize with SSE2.
    # We can process 4 doubles at a time with SSE2.
    
    # Let's do:
    # 1. Process elements in chunks of 4 using SSE2
    # 2. Handle remaining elements scalarly
    
    # But we need to be careful: the sum is accumulated into a single scalar.
    # We can accumulate 4 partial sums in one register, but they all go into the same scalar.
    # So we'd need to add them one by one, or use multiple accumulators.
    
    # Let's keep it simple: scalar loop with SSE2 multiply and add.
    
    # Actually, for a cleaner approach, let me just do a scalar loop:
    
    .Lloop:
    test %rcx, %rcx
    jle .Lend_loop
    
    # Load x[i] into xmm1
    movsd (%rdx), %xmm1
    
    # Compute x[i] * x[i]
    mulpd %xmm1, %xmm1    # Wait, mulpd multiplies both doubles in the register. 
    # Actually, we only have one value in xmm1. Let's use mulsd.
    # Let me redo this.
    
    # Let's restart the loop body:
    # Load x[i] into xmm1
    # Multiply xmm1 by itself -> xmm1 = x[i]*x[i]
    # Add to xmm0 (accumulated sum)
    
    # I already did xorpd %xmm0, %xmm0 above. Let me restructure.
    
    # Actually, I made a mess. Let me write it cleanly.

    # Let me rewrite the whole function more carefully.

    # Actually, let me just provide a clean implementation:
    
    # The issue is I started writing inline. Let me provide the complete clean version below.

    # For now, continue with the current approach but fix the instructions:
    # I used mulpd which is wrong. Let me fix.
    
    # Since I'm in the middle of the loop and already loaded into xmm1, let me just:
    # - multiply xmm1 by itself using mulsd (but mulsd is scalar)
    # Actually, movsd loads one double. To multiply two copies, I can do:
    #   mulpd will multiply element 0 with element 0 and element 1 with element 1.
    # Since we only care about element 0, mulpd %xmm1, %xmm1 works but is wasteful.
    # Let's use mulsd %xmm1, %xmm1 for clarity, or just mulpd.
    
    # Let's use mulpd since we already have the value in the low double.
    # Actually no, movsd puts the value in the low double and zero-extends the high? 
    # No, movsd moves the low double and preserves the high? Let me check.
    # movsd from memory to xmm: moves the 8 bytes from memory to the low 8 bytes of the xmm register.
    # The high 8 bytes are preserved. Since we did xorpd %xmm0, %xmm0 but not xmm1, xmm1 might have garbage in high bits.
    # But mulpd multiplies both halves. If high half is garbage, it doesn't matter because we only use low half with addsd.
    
    # So: mulpd %xmm1, %xmm1 is fine, then addsd %xmm1, %xmm0.
    
    mulpd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    # Increment pointer
    addq $8, %rdx
    # Decrement counter
    decq %rcx
    jmp .Lloop

.Lend_loop:
    # Compute sqrt of the sum
    sqrtsd %xmm0, %xmm0
    
    # Return in %xmm0
    ret
    .size nrm2, .-nrm2
