    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n
    # rsi = x
    
    # Compute vector loop limit: rcx = (n / 4) * 4
    # n is at least 1
    
    # Save n to rax for use in tail comparison
    mov    %rdi, %rax       # rax = n
    
    # Compute (n / 4) * 4
    mov    %rdi, %rcx       # rcx = n
    and    $-4, %rcx        # rcx = n & ~3 = (n/4)*4
    
    # Initialize accumulators
    xorps  %xmm0, %xmm0     # xmm0 = 0.0 (scalar tail accumulator)
    vpxor  %ymm0, %ymm0, %ymm0  # ymm0 = 0.0 (vector accumulator)
    
    # rdi will be the loop counter for vector loop
    # Start at 0
    xor    %rdi, %rdi       # rdi = i = 0
    
    # Vector loop: process 4 doubles at a time
    .Lvector_loop:
        cmp    %rcx, %rdi
        jge    .Lvector_done
    
        vmovupd  %ymm1, (%rsi)       # load x[i..i+3]
        vmulpd   %ymm1, %ymm1, %ymm1 # x[i]^2
        vaddpd   %ymm0, %ymm0, %ymm1 # accumulate
        
        add    $32, %rsi             # advance pointer by 32 bytes (4 doubles)
        add    $4, %rdi              # advance index by 4
        
        jmp    .Lvector_loop
    
    .Lvector_done:
    
    # Tail loop: process remaining elements (0 to 3)
    # rdi is currently at rcx (multiple of 4)
    # Need to go until rax (n)
    
    .Ltail_loop:
        cmp    %rax, %rdi
        jge    .Ltail_done
        
        vmovsd  %ymm1, (%rsi)        # load x[i] into ymm1 (zeroes upper bits)
        vmulpd  %ymm1, %ymm1, %ymm1  # x[i]^2
        vaddpd  %ymm0, %ymm0, %ymm1  # accumulate into ymm0
        
        add    $8, %rsi              # advance pointer by 8 bytes
        inc    %rdi                  # advance index by 1
        
        jmp    .Ltail_loop
    
    .Ltail_done:
    
    # Now reduce ymm0 (which holds 4 partial sums) + xmm0 (tail sum, which is 0 actually since we added to ymm0)
    # Wait, in the plan, I had a separate xmm0 for tail, but in the revised plan I used ymm0 for everything.
    # Let's trace: 
    # ymm0 was initialized to 0.
    # Vector loop adds to ymm0.
    # Tail loop adds to ymm0.
    # So ymm0 holds [S0, S1, S2, S3] where S_k are sums of squares for indices congruent to k mod 4.
    # We need total sum = S0 + S1 + S2 + S3.
    # xmm0 is still 0.0 from initialization.
    
    # Reduce ymm0 to a scalar
    # Get low 64 bits of ymm0 (S0)
    vmovq    %xmm1, %ymm0         # xmm1 = S0 (lower 64 bits of ymm0)
    
    # Add S0 to xmm0
    addsd    %xmm0, %xmm0, %xmm1  # xmm0 += S0 (xmm0 was 0, so now xmm0 = S0)
    
    # Get high 128 bits of ymm0 (S2, S3)
    vextractf128 %xmm2, %ymm0, 1  # xmm2 = [S2, S3]
    
    # Add S2 to xmm0
    addsd    %xmm0, %xmm0, %xmm2  # xmm0 += S2 (now S0 + S2)
    
    # Add S3 to xmm0
    # We need to move S3 (high 64 bits of xmm2) to a position we can addsd with.
    # movhlps moves high 64 bits of xmm2 to low 64 bits of dest?
    # movhlps xmm2, xmm2: moves high 64 of xmm2 to low 64 of xmm2?
    # Actually, simpler: use unpckhpd or just another extract?
    # Let's use a temporary.
    # xmm2 currently holds [S2, S3].
    # We want to add S3.
    # We can do:
    # movhpd or unpck?
    # Let's just use a scratch register xmm3.
    movhlps  %xmm3, %xmm2         # xmm3 low 64 = S3
    addsd    %xmm0, %xmm0, %xmm3  # xmm0 += S3
    
    # Now xmm0 holds the total sum of squares.
    
    # Compute square root
    sqrtsd   %xmm0, %xmm0         # xmm0 = sqrt(total)
    
    # Cleanup YMM upper bits to avoid penalty for caller
    vzeroupper
    
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
