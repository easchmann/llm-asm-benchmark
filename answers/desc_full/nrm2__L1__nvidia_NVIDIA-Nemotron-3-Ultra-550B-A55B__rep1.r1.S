.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Return double in xmm0

    mov     %rdi, %rax            # rax = n
    mov     %rax, %rcx
    shr     $4, %rcx              # rcx = n / 16 (number of 16-double chunks)
    and     $15, %rax             # rax = n % 16 (remainder)

    # Zero four YMM accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    test    %rcx, %rcx
    jz      .Lremainder

.Lvec_loop:
    # Load 16 doubles (4 YMM registers)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Square
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi            # advance pointer by 16 doubles (128 bytes)
    dec     %rcx
    jnz     .Lvec_loop

.Lsum_accumulators:
    # Combine the four accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # add low and high halves (2 doubles in xmm0)
    vhaddpd      %xmm0, %xmm0, %xmm0  # horizontal add -> both doubles hold total sum

.Lremainder:
    test    %rax, %rax
    jz      .Lsqrt

    mov     %rax, %rcx            # remainder count
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # square root of the sum
    ret

.size nrm2, .-nrm2
