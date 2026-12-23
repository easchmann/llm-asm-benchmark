.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Return: xmm0 = double (dot product)

    # Zero 4 YMM accumulators (ymm0..ymm3)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx            # rcx = n
    shrq    $4, %rcx              # rcx = n / 16 (each iter processes 16 doubles = 4 YMM)
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvec_loop:
    # Load 4 YMM from x and y, multiply, accumulate into ymm0..ymm3
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi            # 16 * 8 bytes
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Lremainder:
    andq    $15, %rdi             # rdi = n % 16
    jz      .Lreduce

    # Process remainder in chunks of 4 (one YMM)
    cmpq    $4, %rdi
    jb      .Lscalar_loop

.Lvec4_loop:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0   # accumulate into first accumulator
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvec4_loop

.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Lreduce

.Lscalar_loop_body:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0   # add to low 64 bits of ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop_body

.Lreduce:
    # Reduce each YMM accumulator to XMM (add high 128 to low 128)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd       %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd       %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3

    # Sum the four XMM accumulators (each holds 2 partial sums)
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 now has 4 partial sums [s3, s2, s1, s0]

    # Horizontal sum of 4 doubles in xmm0
    vpermilpd $0xB1, %xmm0, %xmm1   # swap adjacent pairs: [s2, s3, s0, s1]
    vaddpd    %xmm1, %xmm0, %xmm0   # [s2+s3, s3+s2, s0+s1, s1+s0]
    vhaddpd   %xmm0, %xmm0, %xmm0   # low 64 bits = (s0+s1)+(s2+s3) = total sum

    ret

.size dot, .-dot
