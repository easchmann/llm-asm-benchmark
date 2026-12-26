    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)

    # Initialize accumulators for the vector loop
    vpxor %ymm0, %ymm0, %ymm0  # acc0 = 4 doubles of 0.0
    vpxor %ymm1, %ymm1, %ymm1  # acc1 = 4 doubles of 0.0

    # Check if we have at least 8 elements to process in the main loop
    cmpq $8, %rdi
    jl .LHorizontalSum    # If less than 8, use a safe simple loop

.LVectorLoop:
    # Load 4 doubles (256 bits) from x and y
    vmovupd (%rsi), %ymm4
    vmovupd (%rsi, %rdi, 8), %ymm5   # Offset by n (x+n)
    
    vmovupd (%rdx), %ymm6
    vmovupd (%rdx, %rdi, 8), %ymm7   # Offset by n (y+n)

    vmulpd %ymm4, %ymm6, %ymm4
    vmulpd %ymm5, %ymm7, %ymm5

    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1

    addq $4, %rsi
    addq $4, %rdx
    subq $4, %rdi

    cmpq $8, %rdi
    jge .LVectorLoop

.LHorizontalSum:
    # Sum the accumulators
    vaddpd %ymm0, %ymm1, %ymm0
    
    # Horizontal addition of ymm0 (4 doubles)
    # Extract high 128 bits to xmm1 and add to low 128 bits of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0  # xmm0 now has 2 partial sums
    
    # Unpack and add: [a, b] -> [a+b, a+b]
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now the total sum of the vector part is in the lower 64 bits of xmm0

.LProcessRemainder:
    testq %rdi, %rdi
    jz .LFinish

    vmovsd (%rsi), %xmm1   # Load x[i]
    vmulsd (%rdx), %xmm1, %xmm1   # Multiply by y[i]
    vaddsd %xmm1, %xmm0, %xmm0    # Accumulate

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rdi
    jmp .LProcessRemainder

.LFinish:
    vzeroupper
    ret

    .size dot, .-dot
