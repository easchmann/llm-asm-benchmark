    .text
    .globl dot
dot:
    # Load n into rcx
    movq    %rdi, %rcx
    # Pointers in rsi (x) and rdx (y)
    
    # Check if n is large enough for AVX2 (>= 4)
    cmpq    $4, %rcx
    jl      .Lscalar

    # Initialize AVX2 accumulators
    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0.0
    vxorpd  %ymm1, %ymm1, %ymm1    # second accumulator

    # Main vectorized loop (process 4 doubles at a time)
    movq    %rcx, %r8
    shrq    $2, %r8                # number of 4-element blocks
    testq   %r8, %r8
    jz      .Lvector_done

.Lvector_loop:
    vmovupd (%rsi), %ymm2          # load 4 doubles from x
    vmovupd (%rdx), %ymm3          # load 4 doubles from y
    vmulpd  %ymm3, %ymm2, %ymm2    # multiply
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate into ymm0
    vmovupd 32(%rsi), %ymm2        # next block from x
    vmovupd 32(%rdx), %ymm3        # next block from y
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1    # accumulate into ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r8
    jnz     .Lvector_loop

    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

.Lvector_done:
    # Reduce the four lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Move result to xmm0 (already there)
    vmovsd  %xmm0, %xmm0, %xmm0    # ensure xmm0 has our sum

    # Handle remainder (n % 4)
    andq    $3, %rcx               # remainder count
    jz      .Ldone

    # Scalar loop for the remaining elements
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.Lscalar:
    # Initialize sum to zero in xmm0
    xorpd   %xmm0, %xmm0
    jmp     .Lscalar_loop
