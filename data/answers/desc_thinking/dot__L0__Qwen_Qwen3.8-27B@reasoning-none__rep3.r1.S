    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0

    # Save n in rcx (using rcx since it's a caller-saved reg we can use)
    movq rcx, rdi

    # Initialize accumulator to 0.0
    xorps xmm0, xmm0

    # Check if we have at least 4 elements for AVX main loop
    cmpq rcx, $4
    jb .Ltail

    # Main loop: process 4 doubles at a time using YMM registers
    # We use unaligned loads to be safe
.Lloop:
    # Load 4 doubles from x
    vmovupd ymm1, (rsi)
    # Load 4 doubles from y
    vmovupd ymm2, (rdx)
    # Multiply element-wise
    vmulpd ymm1, ymm1, ymm2

    # Add to accumulator in xmm0
    # We need to reduce ymm1 to a scalar add
    # ymm1 = [d0, d1, d2, d3]
    # Get high 128 bits into xmm3
    vextracthi128 xmm3, ymm1, 1
    # Get low 128 bits into xmm2
    vmovlpd xmm2, ymm1, 0

    # Add the two 128-bit halves
    vaddpd xmm2, xmm2, xmm3

    # Now xmm2 = [d0+d2, d1+d3]
    # We want d0+d2+d1+d3
    # Shuffle to get [d1+d3, d1+d3]
    vshufpd xmm3, xmm2, xmm2, 1
    # Add: xmm2 = [d0+d2+d1+d3, d1+d3+d0+d2]
    vaddpd xmm2, xmm2, xmm3

    # Add the result (low 64 bits of xmm2) to xmm0
    vaddsd xmm0, xmm0, xmm2

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq rsi, $32
    addq rdx, $32
    subq rcx, $4

    # Check if we have at least 4 more elements
    cmpq rcx, $4
    jnb .Lloop

    # Tail handling: process remaining 0-3 elements
    testq rcx, rcx
    jz .Ldone

.Ltail_loop:
    # Load scalar double from x
    vmovsd xmm1, (rsi)
    # Load scalar double from y
    vmulsd xmm1, xmm1, (rdx)
    # Add to accumulator
    vaddsd xmm0, xmm0, xmm1

    # Advance pointers by 8 bytes
    addq rsi, $8
    addq rdx, $8
    decq rcx
    jnz .Ltail_loop

.Ldone:
    ret

    # If n < 4, we go here
.Ltail:
    testq rcx, rcx
    jz .Ldone2

.Ltail_loop2:
    # Load scalar double from x
    vmovsd xmm1, (rsi)
    # Load scalar double from y
    vmulsd xmm1, xmm1, (rdx)
    # Add to accumulator
    vaddsd xmm0, xmm0, xmm1

    # Advance pointers by 8 bytes
    addq rsi, $8
    addq rdx, $8
    decq rcx
    jnz .Ltail_loop2

.Ldone2:
    ret

    .size dot, .-dot
