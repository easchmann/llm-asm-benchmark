    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n (>=1), rsi = x
    # Use AVX2 (4 doubles per vector)

    # Zero vector accumulator ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # vector_count = n >> 2
    movq   %rdi, %rcx
    shrq   $2, %rcx

    # Test vector loop
    testq  %rcx, %rcx
    jz     .Ltail

.Lvector_loop:
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvector_loop

.Ltail:
    # remainder = n & 3
    movq   %rdi, %rcx
    andq   $3, %rcx

    # scalar accumulator xmm2 = 0
    vxorpd %xmm2, %xmm2, %xmm2

    testq  %rcx, %rcx
    jz     .Lreduce

.Lscalar_loop:
    movsd  (%rsi), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm2
    addq   $8, %rsi
    decq   %rcx
    jnz    .Lscalar_loop

.Lreduce:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    # Step 1: Extract high 128 bits and add to low
    vextractf128 $1, %ymm0, %xmm3   # xmm3 = [y2, y3] (high)
    vaddpd  %xmm3, %xmm0, %xmm0     # xmm0 = [y0+y2, y1+y3]
    
    # Step 2: Now xmm0 has two doubles. Shuffle to get sum of both.
    # Move the upper double to the lower position and add
    vshufpd $1, %xmm0, %xmm0, %xmm1 # xmm1 = [y1+y3, y0+y2] (swapped)
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = (y0+y2) + (y1+y3)
    # Now xmm0[0] contains total vector sum

    # Add scalar tail sum
    addsd   %xmm2, %xmm0

    # Square root
    sqrtsd  %xmm0, %xmm0

    # Avoid AVX-SSE transition penalties
    vzeroupper

    ret
    .size nrm2, .-nrm2
