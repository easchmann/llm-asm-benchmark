    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    # Save n in rcx
    movq %rdi, %rcx

    # Initialize accumulator to 0.0
    xorps %xmm0, %xmm0

    # Main loop: process 4 doubles at a time using YMM registers
    # Loop while we have at least 4 elements
    testq %rcx, %rcx
    jz .Ltail

.Lloop:
    # Check if we have at least 4 elements remaining
    cmpq $4, %rcx
    jb .Ltail

    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2
    # Multiply element-wise
    vmulpd %ymm2, %ymm1, %ymm1

    # Reduce ymm1 to a scalar sum
    # ymm1 = [d0, d1, d2, d3]
    # Add high 128 bits to low 128 bits
    vaddpd %ymm1, %ymm1, %ymm3  # This won't work as intended

    # Let's use a different approach:
    # Extract the two 128-bit halves and add them
    vextractf128 $0, %ymm1, %xmm1
    vextractf128 $1, %ymm1, %xmm2
    # Add the two 128-bit halves: xmm1 = [d0+d2, d1+d3]
    vaddpd %xmm2, %xmm1, %xmm1
    # Now add the two elements in xmm1
    # Use a shuffle to swap and add
    vshufpd $1, %xmm1, %xmm1, %xmm2  # xmm2 = [d1+d3, d0+d2]
    vaddpd %xmm2, %xmm1, %xmm1        # xmm1 = [d0+d2+d1+d3, d1+d3+d0+d2]

    # Add the result (low 64 bits of xmm1) to xmm0
    vaddsd %xmm1, %xmm0, %xmm0

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx

    # Check if we have at least 4 more elements
    cmpq $4, %rcx
    jnb .Lloop

.Ltail:
    # Tail handling: process remaining elements one by one
    testq %rcx, %rcx
    jz .Ldone

.Ltail_loop:
    # Load scalar double from x
    vmovsd (%rsi), %xmm1
    # Load scalar double from y and multiply
    vmulsd (%rdx), %xmm1, %xmm1
    # Add to accumulator
    vaddsd %xmm1, %xmm0, %xmm0

    # Advance pointers by 8 bytes
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Ltail_loop

.Ldone:
    ret

    .size dot, .-dot
