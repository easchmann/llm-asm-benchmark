.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Save output pointer to stack because we need more registers
    # and %rdx is standard source/dest often. We have plenty of registers though.
    # Let's use %r8 for 'out'.
    movq %rdx, %r8
    
    xorq %rcx, %rcx        # rcx = index i
    
    cmpq $8, %rdi
    jl .Lscalar_init       # Go to scalar handling if n < 8

    # Initialize YMM prefix register (total sum from previous blocks)
    vpxor %ymm2, %ymm2, %ymm2 # ymm2 = 0 (global prefix sum)

.Lvector_loop:
    cmpq $8, %rdi
    jl .Lvec_to_scalar

    # Load 8 longs (64 bytes) from a[i] into ymm4
    vmovdqu (%rsi, %rcx, 8), %ymm4

    # Step 1: Add adjacent elements (shift right 8 bytes within lanes)
    vpsrldq $8, %ymm4, %ymm5    # ymm5 = shifted right 8 bytes
    vpaddq %ymm4, %ymm5, %ymm4  # ymm4 = partial sums (1 step)

    # Step 2: Add 2-back (shift right 16 bytes within lanes)
    vpsrldq $16, %ymm4, %ymm5   # ymm5 = shifted right 16 bytes
    vpaddq %ymm4, %ymm5, %ymm4  # ymm4 = prefix sums within 128-bit lanes
    
    # ymm4 low lane: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    # ymm4 high lane: [a4, a4+a5, a4+a5+a6, a4+a5+a6+a7]

    # Step 3: Carry from low lane to high lane
    # Extract the sum of the low lane (element 3) and add to high lane
    vpermq $0xFF, %ymm4, %ymm5  # Brodcast element 3 (last of low lane) to all
    vextracti128 $0x01, %ymm4, %xmm6 # Extract high lane
    vpaddq %xmm5, %xmm6, %xmm6       # Add carry to high lane elements
    vinserti128 $0x01, %xmm6, %ymm4, %ymm4 # Put high lane back into ymm4

    # Step 4: Add global prefix sum (sum of all previous elements)
    vpaddq %ymm2, %ymm4, %ymm4

    # Store result
    vmovdqu %ymm4, (%r8, %rcx, 8)

    # Step 5: Update global prefix sum (ymm2)
    # The new total is the last element of the high lane of ymm4
    vpermq $0xFF, %ymm4, %ymm2 # Broadcast last element to whole ymm2 for next iter

    addq $8, %rcx
    subq $8, %rdi
    jmp .Lvector_loop

.Lvec_to_scalar:
    # Move global prefix to scalar register for scalar loop
    vmovq %xmm2, %rax # rax = running total
    
    jmp .Lscalar_loop

.Lscalar_init:
    xorq %rax, %rax # rax = 0 (running total)

.Lscalar_loop:
    testq %rdi, %rdi
    jz .Ldone
    
    movq (%rsi, %rcx, 8), %rdi # Load a[i] into rdi (reuse rdi as temp)
    addq %rdi, %rax            # rax += a[i]
    movq %rax, (%r8, %rcx, 8)  # out[i] = rax
    
    addq $1, %rcx
    subq $1, %rdi
    testq %rdi, %rdi
    jnz .Lscalar_loop

.Ldone:
    ret
