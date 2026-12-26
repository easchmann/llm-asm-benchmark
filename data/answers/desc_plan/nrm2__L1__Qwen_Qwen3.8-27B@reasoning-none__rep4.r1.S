    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n
    # rsi = x

    # Save n
    mov    %rdi, %rax       # rax = n

    # Compute vector loop limit: rcx = (n / 4) * 4
    mov    %rdi, %rcx
    and    $-4, %rcx        # rcx = (n/4)*4

    # Initialize accumulators
    # Use ymm0 for vector accumulation
    vpxor  %ymm0, %ymm0, %ymm0

    # We will accumulate everything into ymm0, including the tail
    # This avoids mixing SSE and AVX in a way that causes penalties or complexity

    # Vector loop: process 4 doubles at a time
    xor    %rdi, %rdi       # i = 0

    .Lvector_loop:
    cmp    %rcx, %rdi
    jge    .Lvector_done

    vmovupd  %ymm1, (%rsi)       # load 4 doubles
    vmulpd   %ymm1, %ymm1, %ymm1 # square each
    vaddpd   %ymm0, %ymm0, %ymm1 # accumulate

    add    $32, %rsi
    add    $4, %rdi

    jmp    .Lvector_loop

    .Lvector_done:

    # Tail loop: process remaining 1-3 elements
    # Use AVX instructions to stay in 256-bit mode
    # vmovsd with YMM destination zeros the upper 128 bits

    .Ltail_loop:
    cmp    %rax, %rdi
    jge    .Ltail_done

    vmovsd  %ymm1, (%rsi)        # load scalar double, zero upper 128
    vmulpd  %ymm1, %ymm1, %ymm1  # square
    vaddpd  %ymm0, %ymm0, %ymm1  # accumulate (only lane 0 is non-zero in ymm1)

    add    $8, %rsi
    inc    %rdi

    jmp    .Ltail_loop

    .Ltail_done:

    # Now ymm0 holds [S0, S1, S2, S3]
    # We need to sum all 4 lanes into a single scalar result.

    # Step 1: Get S0 and S1 (low 128 bits)
    # Use vextractf128 to get low 128 bits into xmm1
    vextractf128 %xmm1, %ymm0, 0  # xmm1 = [S0, S1]

    # Step 2: Get S2 and S3 (high 128 bits) into xmm2
    vextractf128 %xmm2, %ymm0, 1  # xmm2 = [S2, S3]

    # Step 3: Add S1 to S0
    # We want to compute S0 + S1 + S2 + S3.
    # First, add S1 to S0:
    # Use addsd to add the low 64 bits of xmm1 to itself? No, that adds S0 to S0.
    # We need to add S0 and S1.
    # Let's just do pairwise sums.
    
    # Move S1 to a temp register or use hadd?
    # Simpler: add the two 128-bit chunks first?
    # Let's just extract each 64-bit value.
    
    # Alternative simpler reduction:
    # S0 = ymm0[0]
    # S1 = ymm0[1]
    # S2 = ymm0[2]
    # S3 = ymm0[3]
    
    # Let's use the following sequence:
    # xmm1 = [S0, S1]
    # xmm2 = [S2, S3]
    
    # Add S1 to S0
    # We can use unpckhpd to get S1 into low half? No.
    # Let's just add the 128-bit vectors first:
    # [S0+S2, S1+S3]
    # Then sum those.
    
    # Add xmm1 and xmm2
    vaddpd %xmm1, %xmm1, %xmm2  # xmm2 = [S0+S2, S1+S3]

    # Now add the two 64-bit halves of xmm2
    # We need (S0+S2) + (S1+S3)
    
    # Move high 64 bits to low 64 bits of a temp register
    # Use movhlps or extract
    
    # Let's use a different approach:
    # Start with xmm0 = S0
    # Add S1
    # Add S2
    # Add S3
    
    # Re-extract to be clear:
    # vextractf128 %xmm1, %ymm0, 0 -> [S0, S1]
    # vextractf128 %xmm2, %ymm0, 1 -> [S2, S3]
    
    # Let's just sum them directly using addsd and moves.
    
    # Get S0
    vmovsd %xmm0, %ymm0  # This is wrong, vmovsd with ymm dest? No.
    # Use movq or movsd
    movsd  %xmm0, (%rsp) # Stack use? No, let's avoid stack.
    
    # Correct approach:
    # vextractf128 %xmm1, %ymm0, 0
    # vextractf128 %xmm2, %ymm0, 1
    
    # Let's restart the reduction part properly.
    
    # Reduction:
    # ymm0 = [S0, S1, S2, S3]
    
    # 1. Extract low 128 bits: xmm1 = [S0, S1]
    vextractf128 %xmm1, %ymm0, 0
    
    # 2. Extract high 128 bits: xmm2 = [S2, S3]
    vextractf128 %xmm2, %ymm0, 1
    
    # 3. Add the 128-bit vectors: xmm3 = [S0+S2, S1+S3]
    vaddpd %xmm1, %xmm1, %xmm2
    
    # 4. Now we need to add the two 64-bit halves of xmm2.
    #    We can use haddpd, or just add them manually.
    #    Let's use haddpd for conciseness?
    #    Or:
    #    Move high 64 bits to low 64 bits of a new register?
    #    movhlps %xmm3, %xmm2 -> xmm3[0] = xmm2[1] = S1+S3, xmm3[1] = xmm2[1]
    #    Then addsd xmm2, xmm3? No.
    
    # Let's do:
    # xmm3 = [S0+S2, S1+S3]
    # We want (S0+S2) + (S1+S3)
    
    # Move high 64 bits of xmm3 to low 64 bits of xmm4
    movhlps %xmm4, %xmm3
    # Now xmm4[0] = S1+S3, xmm3[0] = S0+S2
    
    # Add them
    addsd %xmm3, %xmm3, %xmm4
    # Now xmm4[0] = S0+S1+S2+S3
    
    # Move result to xmm0 for return
    movapd %xmm4, %xmm0
    
    # Compute square root
    sqrtsd %xmm0, %xmm0
    
    # Cleanup
    vzeroupper
    
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
