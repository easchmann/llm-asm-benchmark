    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    # Save n in rcx (rcx is caller-saved, we can use it)
    movq %rdi, %rcx

    # Initialize accumulator to 0.0
    xorps %xmm0, %xmm0

    # Check if we have at least 4 elements for AVX main loop
    cmpq $4, %rcx
    jb .Ltail

    # Main loop: process 4 doubles at a time using YMM registers
    # We use unaligned loads to be safe
.Lloop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2
    # Multiply element-wise
    vmulpd %ymm2, %ymm1, %ymm1

    # Add to accumulator in xmm0
    # We need to reduce ymm1 to a scalar add
    # ymm1 = [d0, d1, d2, d3]
    # Get high 128 bits into xmm3
    vpermq $0x54, %ymm1, %ymm3
    vextractf128 $1, %ymm3, %xmm3
    # Get low 128 bits into xmm2
    vextractf128 $0, %ymm1, %xmm2

    # Now xmm2 = [d0, d1], xmm3 = [d2, d3]
    # Add the two 128-bit halves
    vaddpd %xmm3, %xmm2, %xmm2

    # Now xmm2 = [d0+d2, d1+d3]
    # We want d0+d2+d1+d3
    # Shuffle to get [d1+d3, d0+d2]
    vshufpd $1, %xmm2, %xmm2, %xmm3
    # Add: xmm2 = [d0+d2+d1+d3, d1+d3+d0+d2]
    vaddpd %xmm3, %xmm2, %xmm2

    # Add the result (low 64 bits of xmm2) to xmm0
    vaddsd %xmm2, %xmm0, %xmm0

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx

    # Check if we have at least 4 more elements
    cmpq $4, %rcx
    jnb .Lloop

    # Tail handling: process remaining 0-3 elements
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

    # If n < 4, we go here
.Ltail:
    testq %rcx, %rcx
    jz .Ldone2

.Ltail_loop2:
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
    jnz .Ltail_loop2

.Ldone2:
    ret

    .size dot, .-dot
