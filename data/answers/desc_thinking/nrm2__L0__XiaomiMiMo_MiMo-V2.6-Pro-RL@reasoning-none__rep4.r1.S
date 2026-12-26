.global nrm2
.text
nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)

    # Initialize accumulators
    vpxor %ymm4, %ymm4, %ymm4   # YMM4 is the primary 256-bit accumulator
    vpxor %ymm5, %ymm5, %ymm5   # YMM5 is the secondary 256-bit accumulator
    vpxor %xmm6, %xmm6, %xmm6   # XMM6 is the 128-bit accumulator for tail/cleanup
    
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
    # XMM6 = [Sum_low, Sum_high]

    # Handle scalar tail (up to 3 remaining elements)
    # Reverse rcx to be bytes remaining
    sub %rsi, %rcx              # rcx = bytes remaining (0, 8, 16, 24)
    cmp $0, %rcx
    je .Lfinalize

.Lscalar_loop:
    vmovsd (%rsi), %xmm0
    vfmadd231sd %xmm0, %xmm0, %xmm6 # Add to XMM6[0] (degenerate scalar spec, sum in lane 0)
    add $8, %rsi
    sub $8, %rcx
    cmp $0, %rcx
    jg .Lscalar_loop

.Lfinalize:
    # Horizontal sum of XMM6
    # Permute high lane to low
    vunpckhpd %xmm6, %xmm6, %xmm1 
    
    # Add lanes
    vaddsd %xmm1, %xmm6, %xmm0  # XMM0 = Sum_low + Sum_high
    
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret
