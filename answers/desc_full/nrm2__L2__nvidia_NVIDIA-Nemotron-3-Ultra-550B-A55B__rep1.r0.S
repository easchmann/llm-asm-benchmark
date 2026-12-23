.section .text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    # rdi = n (long), rsi = x (const double*)
    # Return value in xmm0 (double)

    # Check if n < 16, jump to scalar loop
    mov     rcx, rdi
    shr     rcx, 4          # rcx = n / 16
    jz      .L_scalar_start

    # Initialize four YMM accumulators to zero
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

.L_vector_loop:
    # Load 4 doubles (32 bytes) into each of four YMM registers
    vmovupd ymm4, [rsi]
    vmovupd ymm5, [rsi + 32]
    vmovupd ymm6, [rsi + 64]
    vmovupd ymm7, [rsi + 96]

    # Square each element
    vmulpd  ymm4, ymm4, ymm4
    vmulpd  ymm5, ymm5, ymm5
    vmulpd  ymm6, ymm6, ymm6
    vmulpd  ymm7, ymm7, ymm7

    # Accumulate
    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    add     rsi, 128        # advance pointer by 16 doubles (128 bytes)
    dec     rcx
    jnz     .L_vector_loop

    # Combine the four accumulators into ymm0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0    # xmm0[0] now holds the total sum

.L_scalar_start:
    # Process remainder elements (n % 16)
    mov     rdx, rdi
    and     rdx, 15             # rdx = n % 16
    test    rdx, rdx
    jz      .L_sqrt

    mov     rcx, rdx            # loop counter

.L_scalar_loop:
    vmovsd  xmm1, [rsi]         # load one double
    vmulsd  xmm1, xmm1, xmm1    # square
    vaddsd  xmm0, xmm0, xmm1    # accumulate into xmm0[0]
    add     rsi, 8
    dec     rcx
    jnz     .L_scalar_loop

.L_sqrt:
    vsqrtsd xmm0, xmm0, xmm0    # sqrt of the sum
    ret

.size nrm2, .-nrm2
