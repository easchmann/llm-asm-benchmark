.section .text
.globl dot
.type dot, @function
.p2align 4
dot:
    # Zero accumulators: ymm0-ymm3 for vector, xmm4 for scalar remainder
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4

    testq   %rdi, %rdi          # n <= 0 check (though n >= 1 per spec)
    jle     .Lhorizontal_sum

    # Main loop: process 16 elements (4 YMM vectors) per iteration
    movq    %rdi, %rcx
    shrq    $4, %rcx            # rcx = n / 16
    jz      .Lremainder

.p2align 4
.Lmain_loop:
    # Load 4 doubles from x and y (32 bytes each)
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0   # ymm0 += ymm4 * ymm5

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1   # ymm1 += ...

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm2   # ymm2 += ...

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3   # ymm3 += ...

    addq    $128, %rsi         # Advance pointers by 16 * 8 = 128 bytes
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lmain_loop

.Lremainder:
    andq    $15, %rdi          # rdi = n % 16
    jz      .Ladd_scalar

    # Handle 8 elements (2 YMM vectors -> use one accumulator)
    cmpq    $8, %rdi
    jl      .Lrem_4
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi

.Lrem_4:
    # Handle 4 elements (1 YMM vector)
    cmpq    $4, %rdi
    jl      .Lrem_scalar
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

.Lrem_scalar:
    # Handle 1-3 elements scalar
    testq   %rdi, %rdi
    jz      .Ladd_scalar
.p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ladd_scalar:
    # Add scalar accumulator (xmm4) to vector accumulator (ymm0 low 64-bit)
    vaddsd  %xmm4, %xmm0, %xmm0

.Lhorizontal_sum:
    # Sum the 4 vector accumulators (ymm0..ymm3) into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits (elements 2,3)
    vaddpd       %xmm1, %xmm0, %xmm0 # Add to low 128 bits (elements 0,1) -> [0+2, 1+3]
    vhaddpd      %xmm0, %xmm0, %xmm0 # Horizontal add -> [sum, sum]

    # Result is in xmm0 (low 64 bits), per System V ABI
    ret

.size dot, .-dot
