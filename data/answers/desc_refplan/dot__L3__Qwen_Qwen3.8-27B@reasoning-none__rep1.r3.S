    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n & ~3 (number of elements to process in vector part)

    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (accumulator for 4 lanes)

    # Pointers for vector loop: we'll use rsi and rdx as running pointers
    # Start at x[0], y[0]
    # We'll iterate rax/4 times, loading 4 doubles each time

    movq    %rax, %rcx             # rcx = number of elements left to process in vector loop (multiple of 4)

.Lvec_loop:
    testq   %rcx, %rcx
    je      .Lvec_done

    # Load 4 doubles from x (rsi) and y (rdx)
    vmovupd (%rsi), %ymm1          # ymm1 = x[0..3]
    vmovupd (%rdx), %ymm2          # ymm2 = y[0..3]

    # Multiply element-wise
    vmulpd  %ymm1, %ymm2, %ymm1    # ymm1 = x * y

    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 += x*y

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement counter
    subq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 contains 4 doubles. In little-endian, the lower 128 bits hold lanes 0,1
    # and upper 128 bits hold lanes 2,3.
    # We want to sum all 4 lanes.

    # Extract upper 128 bits into xmm1
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper 128 bits of ymm0 (lanes 2,3)

    # Add the two 128-bit vectors
    vaddpd    %xmm1, %xmm0, %xmm0  # xmm0 = lane0+lane2, lane1+lane3

    # Shuffle: swap the two doubles in xmm0
    # vshufpd with immediate 1 does: dst[0] = src[1], dst[1] = src[0]
    vshufpd   $0x1, %xmm0, %xmm0, %xmm0  # xmm0 = [lane1+lane3, lane0+lane2]

    # Add the two lanes
    vaddpd    %xmm0, %xmm0, %xmm0  # xmm0 = [total, total]

    # Result is in xmm0, lane 0

    # Now handle scalar remainder
    # rsi and rdx already point to the next unprocessed elements
    # Number of scalar elements = n - (n & ~3) = n & 3
    movq    %rdi, %rcx
    andq    $3, %rcx               # rcx = number of scalar elements to process

.Lscalar:
    testq   %rcx, %rcx
    je      .Ldone

    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
