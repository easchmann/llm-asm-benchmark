.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov     rax, rdi            # rax = n
    mov     rcx, rax
    shr     rcx, 4              # rcx = n / 16 (number of 16-double chunks)
    and     rax, 15             # rax = n % 16 (remainder)

    # Zero four YMM accumulators
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    test    rcx, rcx
    jz      .Lremainder

.Lvec_loop:
    # Load 16 doubles (4 YMM registers)
    vmovupd ymm4, [rsi]
    vmovupd ymm5, 32[rsi]
    vmovupd ymm6, 64[rsi]
    vmovupd ymm7, 96[rsi]

    # Square
    vmulpd  ymm4, ymm4, ymm4
    vmulpd  ymm5, ymm5, ymm5
    vmulpd  ymm6, ymm6, ymm6
    vmulpd  ymm7, ymm7, ymm7

    # Accumulate
    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    add     rsi, 128            # advance pointer by 16 doubles
    dec     rcx
    jnz     .Lvec_loop

.Lsum_accumulators:
    # Combine the four accumulators into ymm0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 xmm1, ymm0, 1  # high 128 bits
    vaddpd  xmm0, xmm0, xmm1    # add low and high halves (2 doubles)
    vhaddpd xmm0, xmm0, xmm0    # horizontal add -> both doubles hold total sum

.Lremainder:
    test    rax, rax
    jz      .Lsqrt

    mov     rcx, rax            # remainder count
.Lscalar_loop:
    vmovsd  xmm1, [rsi]
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    add     rsi, 8
    dec     rcx
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd xmm0, xmm0, xmm0    # square root of the sum
    ret

.size nrm2, .-nrm2
