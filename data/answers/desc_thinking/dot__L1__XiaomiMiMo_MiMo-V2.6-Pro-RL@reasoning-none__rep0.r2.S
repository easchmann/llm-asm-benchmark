    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)

    # Initialize accumulators
    vpxor %ymm0, %ymm0, %ymm0  # acc0
    vpxor %ymm1, %ymm1, %ymm1  # acc1

    # Calculate number of full 4-element chunks
    movq %rdi, %rcx
    shrq $2, %rcx             # rcx = n / 4
    testq %rcx, %rcx
    jz .LTailStart            # If 0 chunks, skip to tail

    # Save pointer positions for tail processing
    movq %rsi, %r8            # r8 = start_x
    movq %rdx, %r9            # r9 = start_y

    # Index for vector loop
    xorq %r10, %r10           # i = 0

.LVectorLoop:
    # Load 4 doubles from x and y
    vmovupd (%rsi, %r10, 8), %ymm2
    vmovupd (%rdx, %r10, 8), %ymm3

    # Multiply and add to accumulators
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Process second 4-element chunk if available for unrolling? 
    # For simplicity and strict bounds checking, stick to 1 chunk per iteration here.
    # (We can unroll safely because rcx counts exactly the chunks).
    
    addq $4, %r10
    cmpq %rcx, %r10
    jb .LVectorLoop

    # Update pointers for tail: advance by 4 * chunks_done
    # Since we processed rcx chunks, and each chunk is 4 doubles:
    leaq (%r8, %rcx, 32), %rsi  # x_tail_start = x + rcx * 4 * 8
    leaq (%r9, %rcx, 32), %rdx  # y_tail_start = y + rcx * 4 * 8

.LTailStart:
    # calculate remainder elements: n % 4
    andq $3, %rdi
    jz .LReduce

.LTailLoop:
    vmovsd (%rsi), %xmm2
    vmulsd (%rdx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .LTailLoop

.LReduce:
    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
