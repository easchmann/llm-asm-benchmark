.section .text
.global nrm2
.type nrm2, @function
.p2align 4
nrm2:
    # Vector accumulators (4 x 256-bit = 16 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Scalar accumulator for remainder loop
    vxorpd  %xmm5, %xmm5, %xmm5

    # rdi = n, rsi = x
    mov     %rdi, %r8           # Save n in r8 for remainder calculation
    shr     $4, %rdi            # rdi = n / 16 (main loop iteration count)
    test    %rdi, %rdi
    jz      .Lremainder

.Lvector_loop:
    # Load 4 x YMM (32 bytes each = 128 bytes = 16 doubles)
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %rsi          # Advance pointer by 16 doubles
    dec     %rdi
    jnz     .Lvector_loop

.Lremainder:
    and     $15, %r8            # r8 = n % 16
    test    %r8, %r8
    jz      .Lhsum

.Lscalar_loop:
    vmovsd  (%rsi), %xmm6       # Load one double
    vmulsd  %xmm6, %xmm6, %xmm6 # Square
    vaddsd  %xmm6, %xmm5, %xmm5 # Accumulate scalar
    add     $8, %rsi
    dec     %r8
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of 4 YMM accumulators -> XMM0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Sum high 128 bits and low 128 bits of YMM0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Horizontal add within XMM0 (2 doubles -> 1 double)
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Add scalar remainder
    vaddsd  %xmm5, %xmm0, %xmm0

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret
