.section .text
.globl dot
.type dot, @function
dot:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return value in XMM0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Initialize 4 YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main loop: process 16 doubles (4 YMM vectors) per iteration
    cmpq    $16, %rdi
    jl      .Lvec4_loop

.Lvec16_loop:
    # Load 4 vectors from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Load 4 vectors from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # Multiply packed doubles
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers and counter
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jge     .Lvec16_loop

    # Combine the 4 partial accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lvec4_loop:
    # Process remaining 4-double chunks (1 YMM vector)
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvec4_loop_body:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvec4_loop_body

    # Horizontal sum of the 4 doubles in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high and low halves
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add pairs
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add again -> sum in all lanes

.Lscalar_loop:
    # Process remaining 1-3 elements scalarly
    testq   %rdi, %rdi
    jz      .Lreturn

.Lscalar_loop_body:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop_body

.Lreturn:
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
