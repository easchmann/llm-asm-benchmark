.section .text
.global dot
.type dot, @function
dot:
    # System V AMD64 calling convention:
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)
    # Return value in %xmm0

    # If n < 4, use pure scalar loop
    cmpq $4, %rdi
    jl .L_scalar

    # Four 256-bit accumulators for ILP
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Main loop: process 16 elements (4×4) per iteration
    movq %rdi, %rcx
    shrq $4, %rcx                 # rcx = n / 16
    testq %rcx, %rcx
    jz .L_remainder_16

.L_loop16:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rsi
    addq $128, %rdx
    decq %rcx
    jnz .L_loop16

    # Combine the four accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

.L_remainder_16:
    # Handle remaining 0–15 elements
    movq %rdi, %rcx
    andq $15, %rcx
    testq %rcx, %rcx
    jz .L_hsum_ymm

    # Process 4 elements at a time
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L_remainder_4

.L_loop4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .L_loop4

.L_remainder_4:
    # Reduce ymm0 → xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Handle final 0–3 elements
    movq %rdi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_done

.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .L_scalar_loop
    jmp .L_done

.L_scalar:
    # Pure scalar path for n < 4
    vxorpd %xmm0, %xmm0, %xmm0
    movq %rdi, %rcx
    jmp .L_scalar_loop

.L_hsum_ymm:
    # Horizontal sum of ymm0 when no 4-element remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_done:
    vzeroupper
    ret
