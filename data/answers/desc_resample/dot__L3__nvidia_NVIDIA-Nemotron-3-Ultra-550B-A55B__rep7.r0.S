.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Return: xmm0 = double (sum of x[i]*y[i])

    # Initialize 4 YMM accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    # Scalar accumulator for remainder
    vxorpd  %xmm0, %xmm0, %xmm0

    # Compute vector loop count (n / 16)
    mov     %rdi, %rcx
    shr     $4, %rcx
    jz      .Lscalar_start

    .p2align 4
.Lvector_loop:
    # Load 4 doubles from x and y (32 bytes each)
    vmovupd (%rsi), %ymm5
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 32(%rsi), %ymm5
    vmovupd 32(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 64(%rsi), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    vmovupd 96(%rsi), %ymm5
    vmovupd 96(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    add     $128, %rsi
    add     $128, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_start:
    # Handle remainder (n % 16)
    mov     %rdi, %rax
    and     $15, %rax
    jz      .Lreduce

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lscalar_loop

.Lreduce:
    # Reduce 4 YMM accumulators into YMM1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # Add scalar remainder (in xmm0) to first lane of YMM1 (xmm1)
    vaddsd  %xmm0, %xmm1, %xmm1

    # Horizontal sum of YMM1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits (lanes 2,3)
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1 = [sum, sum]
    vmovsd  %xmm1, %xmm0            # Return low 64 bits

    vzeroupper
    ret

.size dot, .-dot
