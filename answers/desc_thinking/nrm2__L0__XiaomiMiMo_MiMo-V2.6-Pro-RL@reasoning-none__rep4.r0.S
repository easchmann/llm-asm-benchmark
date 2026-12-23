.global nrm2
.text
nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)

    # Initialize the accumulator s = 0.0
    vpxor %ymm4, %ymm4, %ymm4   # YMM4 is our primary 256-bit accumulator (8x double)
    vpxor %ymm5, %ymm5, %ymm5   # YMM5 is our secondary 256-bit accumulator
    vpxor %xmm6, %xmm6, %xmm6   # XMM6 is our 128-bit accumulator for tail/cleanup
    
    # Calculate end pointer
    lea 0(,%rdi,8), %rcx        # rcx = n * 8
    add %rsi, %rcx              # rcx = x + (n * 8) = end pointer

    cmp $16, %rdi
    jl .Lprocess_cleanup

    # Loop for 16 elements (2 vectors) at a time
.Lloop_16:
    vmovapd (%rsi), %ymm0
    vmovapd 32(%rsi), %ymm1
    
    vfmadd231pd %ymm0, %ymm0, %ymm4
    vfmadd231pd %ymm1, %ymm1, %ymm5
    
    add $64, %rsi
    cmp %rcx, %rsi
    jle .Lloop_16

.Lprocess_cleanup:
    # Check if at least 4 elements remain
    lea 24(%rsi), %rax          # rax = ptr + 3 * 8
    cmp %rax, %rcx
    jl .Lreduce_hsum            # If less than 4 elements remain, skip to reduce

    # Loop for 4 elements at a time
.Lloop_4:
    vmovapd (%rsi), %xmm0
    vfmadd231pd %xmm0, %xmm0, %xmm6
    add $32, %rsi
    lea 24(%rsi), %rax
    cmp %rax, %rcx
    jge .Lloop_4

.Lreduce_hsum:
    # Reduce YMM4 and YMM5 into XMM6
    vextractf128 $1, %ymm4, %xmm0
    vextractf128 $1, %ymm5, %xmm1
    
    vaddpd %xmm0, %xmm4, %xmm4  # XMM4 = sum of YMM4 lanes
    vaddpd %xmm1, %xmm5, %xmm5  # XMM5 = sum of YMM5 lanes
    
    vaddpd %xmm5, %xmm6, %xmm6  # Add YMM5 sum to XMM6
    vaddpd %xmm4, %xmm6, %xmm6  # Add YMM4 sum to XMM6
    # Now XMM6 = [Sum0+1, Sum2+3], where SumN are the partial sums of the array.

    # Check for remaining elements (1 to 3 doubles)
    cmp %rcx, %rsi
    je .Lfinalize

    # Handle up to 3 remaining doubles
    # We need to sum their squares. 
    # A trick using multiplication by a mask of 1.0s is safer regarding 
    # overread protection (e.g., MPX or page boundaries).
    
    vpxor %ymm7, %ymm7, %ymm7
    cmp $8, %rcx                # Check if k < 2 (end - ptr < 16 bytes)
    sub %rsi, %rcx              # rcx = bytes remaining (0 to 24)
    
    # Create a mask of 1.0s and 0.0s based on remaining bytes
    # If rcx=24, mask = 1, 1, 1, 0
    # If rcx=16, mask = 1, 1, 0, 0
    # If rcx=8,  mask = 1, 0, 0, 0
    mov $0x3FF0000000000000, %rax # 1.0 in double
    vpcmpeqd %ymm2, %ymm2, %ymm2 # All 1s
    vpand %ymm2, %ymm2, %ymm2   
    
    # Simple byte-based masking logic
    xor %rdx, %rdx
    mov $1, %rdl
    cmp $8, %rcx
    jle .Lk1
    mov $3, %rdl
    cmp $16, %rcx
    jle .Lk1
    mov $7, %rdl
.Lk1:
    vmovq %rax, %xmm0
    vmovq %rdx, %xmm1
    vpshufb %xmm1, %xmm0, %xmm0 # Broadcast 1.0 bytes according to mask (simplified approach)
    
    # Simpler approach: Just load max 32 bytes, multiply by mask of 1s/0s.
    # We construct a valid YMM mask based on rdx.
    vmovq %rdx, %xmm1
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vpsubb %ymm7, %ymm3, %ymm3  # Reset to all 1s? No.
    
    # Let's use a standard mask table approach for the vector tail
    # Load 32 bytes (might be safe on standard Linux heap, but let's use scalar tail for safety)
    
    # SCALAR TAIL
    # rcx is bytes remaining (8, 16, or 24)
.Lscalar_loop:
    vmovsd (%rsi), %xmm0
    vfmadd231sd %xmm0, %xmm0, %xmm6 # Add to XMM6[0]
    add $8, %rsi
    cmp %rcx, %rsi
    jl .Lscalar_loop

.Lfinalize:
    # Horizontal sum of XMM6
    # XMM6 = [S0, S1] (where S0=S1 because of vaddpd earlier)
    vhaddpd %xmm6, %xmm6, %xmm0 # XMM0 = [S0+S1, S0+S1] = 2*s
    
    # Because we used vaddpd to merge accumulators, we have duplicated the sum.
    # vxorpd with itself, vpermq... wait.
    # Let's trace:
    # XMM6 starts 0.
    # vaddpd XMM4, XMM6 -> XMM6 = Sum4
    # vaddpd XMM5, XMM6 -> XMM6 = Sum4 + Sum5
    # So XMM6 contains the correct sum in both lanes.
    # vhaddpd sums the two lanes. Result is 2*sum.
    
    vsqrtpd %xmm0, %xmm0        # Sqrt of [2s, 2s]
    
    # We need to return sqrt(s), but we calculated sqrt(2s).
    # We need to fix the accumulation logic or divide by sqrt(2).
    # RE-EVALUATING Hsum:
    # If XMM6 = [s, s], vhaddpd gives [2s, 2s].
    # vsqrtpd gives [1.414*sqrt(s), ...].
    # We can just extract one lane of XMM6 *before* hsum if it's [s, s].
    # But after vaddpd XMM5 (which is packed sum), XMM6 becomes [s4_low+s5_low, s4_hi+s5_hi].
    # These are NOT equal. They are partial sums.
    # We MUST use hsum to combine them.
    
    # Correct Hsum:
    # Move high half to low, add, add scalar.
    vunpckhpd %xmm6, %xmm6, %xmm1
    vaddsd %xmm1, %xmm6, %xmm0  # XMM0 = sum
    
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret
