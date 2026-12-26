.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)

    # Save original n for remainder calculation
    mov     %rdi, %r8             # r8 = n

    # Zero four YMM accumulators (16 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %rdi, %rcx            # rcx = n
    shr     $4, %rcx              # rcx = n / 16 (number of 16-element blocks)
    test    %rcx, %rcx
    jz      .L_remainder          # Skip vector loop if n < 16

.L_vector_loop:
    # Load 4 YMM registers (16 doubles)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Square each element
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi            # Advance pointer by 16 * 8 bytes
    dec     %rcx
    jnz     .L_vector_loop

.L_remainder:
    # Handle remaining elements (n % 16)
    mov     %r8, %rcx             # rcx = original n
    and     $15, %rcx             # rcx = n % 16
    test    %rcx, %rcx
    jz      .L_reduce

    vxorpd  %xmm4, %xmm4, %xmm4   # Scalar accumulator

.L_scalar_loop:
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    add     $8, %rsi
    dec     %rcx
    jnz     .L_scalar_loop

    # Add scalar remainder to first vector accumulator
    vaddsd  %xmm4, %xmm0, %xmm0

.L_reduce:
    # Combine the four YMM accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # Add high to low (xmm0 now has 4 partial sums)

    # Horizontal add within xmm0: [a0+a1, a2+a3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0
    # Horizontal add again: [a0+a1+a2+a3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0

    # Square root of the low 64 bits (result)
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret
.size nrm2, .-nrm2
