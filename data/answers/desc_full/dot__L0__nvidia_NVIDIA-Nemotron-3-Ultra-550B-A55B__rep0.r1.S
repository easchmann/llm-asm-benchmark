.section .text
.globl dot
.type dot, @function
dot:
    # Initialize 4 YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    # Scalar accumulator for tail
    vxorpd  %xmm4, %xmm4, %xmm4

    mov     %rdi, %rcx            # rcx = n
    shr     $4, %rcx              # rcx = n / 16 (elements per unrolled iteration)
    jz      .Ltail_setup          # If n < 16, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x and y (32 bytes each) for 4 lanes
    vmovupd (%rsi), %ymm5
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmovupd 32(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm5
    vmovupd 96(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $128, %rsi            # Advance pointers by 16 doubles (128 bytes)
    add     $128, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Ltail_setup:
    mov     %rdi, %rcx            # rcx = n
    and     $15, %rcx             # rcx = n % 16
    jz      .Lhsum                # If remainder is 0, go to horizontal sum

.Ltail_loop:
    vmovsd  (%rsi), %xmm5         # Load scalar double from x
    vmovsd  (%rdx), %xmm6         # Load scalar double from y
    vmulsd  %xmm6, %xmm5, %xmm5   # Multiply
    vaddsd  %xmm5, %xmm4, %xmm4   # Accumulate into scalar register xmm4
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_loop

.Lhsum:
    # Combine the 4 vector accumulators (ymm0-ymm3) into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract high 128 bits (lanes 2,3)
    vaddpd       %xmm1, %xmm0, %xmm0  # Add high and low 128 bits -> xmm0 has lane0+lane2, lane1+lane3
    vpermilpd    $0b01, %xmm0, %xmm1  # Swap the two doubles in xmm0
    vaddpd       %xmm1, %xmm0, %xmm0  # Now low 64 bits of xmm0 hold sum of all 4 lanes

    # Add scalar tail accumulator
    vaddsd  %xmm4, %xmm0, %xmm0

    vzeroupper
    ret

.size dot, .-dot
