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
    and    $-4, %rcx        # rcx = (n/4)*4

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
    vmovupd (%rsi), %ymm1
    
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
    # vmovsd with YMM destination zeroes the upper 128 bits
.Ltail_loop:
    cmp    %rax, %rdi
    jge    .Ltail_done

    # Load single double into low 64 bits of ymm1
    # According to Intel docs, VMOVSD with YMM destination zeroes upper 128 bits
    vmovsd  (%rsi), %xmm1
    
    # Square the element (only low 64 bits matter, others are 0)
    # Using 128-bit operations to stay consistent, but since we are in AVX mode,
    # we should be careful. Actually, mixing 256-bit and 128-bit writes to same register
    # causes penalty. But ymm1 was just written by 256-bit in previous loop iteration (if any)
    # or is zero. To be safe and avoid penalties, let's stick to YMM ops if possible,
    # or accept the penalty on the transition.
    # However, the compiler/asm will handle the mask if we just use vmovsd to xmm1.
    # The penalty occurs when a 256-bit op is followed by a 128-bit op on the same register
    # without vzeroupper. Since we are switching from YMM to XMM here, we might incur a penalty.
    # To avoid this, we could use AVX instructions for the tail too, but vmovsd to YMM
    # zeros the upper bits, so we can do:
    # vmovsd (%rsi), %ymm1  -> ymm1 = [x, 0, 0, 0]
    # vmulpd ymm1, ymm1, ymm1 -> ymm1 = [x^2, 0, 0, 0]
    # vaddpd ymm0, ymm0, ymm1
    # This keeps us in 256-bit mode. Let's use this approach.
    
    vmovsd  (%rsi), %ymm1
    
    # Square the element
    vmulpd  %ymm1, %ymm1, %ymm1
    
    # Accumulate
    vaddpd  %ymm0, %ymm0, %ymm1
    
    add    $8, %rsi         # advance pointer by 1 * 8 bytes
    inc    %rdi             # advance index by 1

    jmp    .Ltail_loop

.Ltail_done:

    # Now ymm0 contains the sum of squares in 4 lanes: [S0, S1, S2, S3]
    # We need to reduce these 4 values into a single scalar value.
    
    # Extract high 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    
    # Extract low 128 bits of ymm0 into xmm2
    vextractf128 $0, %ymm0, %xmm2
    
    # Now xmm1 = [S2, S3] and xmm2 = [S0, S1]
    # Add them
    vaddpd %xmm1, %xmm2, %xmm1  # xmm1 = [S2+S0, S3+S1]
    
    # Now we have [SumEven, SumOdd] in xmm1.
    # We need SumEven + SumOdd.
    
    # Move the high 64 bits of xmm1 to low 64 bits of xmm2.
    movhlps %xmm1, %xmm2
    # Now xmm2[0] = SumOdd, xmm1[0] = SumEven
    
    # Add them
    addsd %xmm2, %xmm1, %xmm1
    # xmm1[0] now contains the total sum of squares
    
    # Move result to xmm0 (standard return register)
    movapd %xmm1, %xmm0
    
    # Compute square root
    sqrtsd %xmm0, %xmm0
    
    # Clear upper 128 bits of YMM registers to avoid state penalty for subsequent code
    vzeroupper
    
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
