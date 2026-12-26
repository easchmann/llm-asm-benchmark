    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n
    # rsi = x

    # Save n in rax for tail loop limit
    mov    %rdi, %rax       # rax = n

    # Compute vector loop limit: rcx = (n / 4) * 4
    # This is the number of elements to process in the vector loop
    mov    %rdi, %rcx
    and    $-4, %rcx        # rcx = (n/4)*4, also acts as loop counter (number of elements done)

    # Initialize vector accumulator to zero
    vpxor  %ymm0, %ymm0, %ymm0

    # rsi points to x, rdi will be our index (0 to n-1)
    xor    %rdi, %rdi       # i = 0

    # Vector loop: process 4 doubles at a time
    # Loop while rdi < rcx
    .Lvector_loop:
    cmp    %rcx, %rdi
    jge    .Lvector_done

    # Load 4 doubles from x[i..i+3]
    vmovupd %ymm1, (%rsi)
    
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    
    # Accumulate
    vaddpd  %ymm0, %ymm0, %ymm1
    
    # Update pointers
    add    $32, %rsi        # advance pointer by 4 * 8 bytes
    add    $4, %rdi         # advance index by 4

    jmp    .Lvector_loop

    .Lvector_done:

    # Tail loop: process remaining elements (1 to 3 elements)
    # We continue using AVX instructions to avoid state penalty
    # vmovsd with YMM destination zeros the upper 128 bits
    .Ltail_loop:
    cmp    %rax, %rdi
    jge    .Ltail_done

    # Load single double into low 64 bits of ymm1
    # According to Intel docs, VMOVSD with YMM destination zeroes upper 128 bits
    vmovsd  %ymm1, (%rsi)
    
    # Square the element (only low 64 bits matter, others are 0)
    vmulpd  %ymm1, %ymm1, %ymm1
    
    # Accumulate
    vaddpd  %ymm0, %ymm0, %ymm1
    
    add    $8, %rsi         # advance pointer by 1 * 8 bytes
    inc    %rdi             # advance index by 1

    jmp    .Ltail_loop

    .Ltail_done:

    # Now ymm0 contains the sum of squares in 4 lanes: [S0, S1, S2, S3]
    # We need to reduce these 4 values into a single scalar value.
    # 
    # Strategy:
    # 1. Add low 128 bits (xmm) and high 128 bits (xmm) to get two sums: S0+S2 and S1+S3
    # 2. Add those two sums together.
    
    # Extract high 128 bits of ymm0 into xmm1
    # vextractf128 xmm1, ymm0, 1
    vextractf128 %xmm1, %ymm0, 1
    
    # ymm0 currently has [S0, S1, S2, S3]
    # We want to add the low 128 bits [S0, S1] to xmm1 [S2, S3]
    # Result will be [S0+S2, S1+S3] in xmm1
    
    # We need to access the low 128 bits of ymm0.
    # We can use vmovq or just use the fact that xmm0 is the low part of ymm0?
    # No, we need to add ymm0[0..1] to xmm1[0..1].
    # Let's move the low 128 bits of ymm0 to xmm2.
    # Actually, we can just add ymm0 to xmm1? No, type mismatch.
    # We need to get the low 128 bits.
    
    # Let's use vextractf128 to get the low 128 bits into xmm2
    vextractf128 %xmm2, %ymm0, 0
    
    # Now xmm1 = [S2, S3] and xmm2 = [S0, S1]
    # Add them
    vaddpd %xmm1, %xmm1, %xmm2  # xmm1 = [S2+S0, S3+S1]
    
    # Now we have [SumEven, SumOdd] in xmm1.
    # We need SumEven + SumOdd.
    
    # We can use movhlps to move high 64 bits to low 64 bits of a temp register?
    # Or just use addsd on the low part and handle the high part?
    # Let's move the high 64 bits of xmm1 to low 64 bits of xmm2.
    movhlps %xmm2, %xmm1
    # Now xmm2[0] = SumOdd, xmm1[0] = SumEven
    
    # Add them
    addsd %xmm1, %xmm1, %xmm2
    # xmm2[0] now contains the total sum of squares
    
    # Move result to xmm0 (standard return register)
    movapd %xmm2, %xmm0
    
    # Compute square root
    sqrtsd %xmm0, %xmm0
    
    # Clear upper 128 bits of YMM registers to avoid state penalty for subsequent code
    vzeroupper
    
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
