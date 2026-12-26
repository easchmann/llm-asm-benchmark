.text
.globl dot
.type dot, @function
.align 16

dot:
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    vxorpd  %ymm0, %ymm0, %ymm0   # sum[0:3] = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # sum[4:7] = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # sum[8:11] = 0
    vxorpd  %ymm3, %ymm3, %ymm3   # sum[12:15] = 0

    movq    %rdi, %rax
    shrq    $4, %rax              # number of 16-element chunks (4 YMM registers * 4 elements = 16)
    testq   %rax, %rax
    je      .Lremainder

.Lvector_loop:
    # Load 4 YMM vectors from x (16 elements = 128 bytes)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    # Load 4 YMM vectors from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # FMA: sum += x * y
    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm9, %ymm5, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rax
    jne     .Lvector_loop

.Lremainder:
    movq    %rdi, %rax
    andq    $15, %rax             # remaining elements (0-15)
    je      .Lhorizontal_sum

    # Point to start of remainder
    leaq    (%rsi,%rax,8), %rsi   # end of x
    leaq    (%rdx,%rax,8), %rdx   # end of y
    negq    %rax
    leaq    (%rsi,%rax,8), %rsi   # start of remainder x
    leaq    (%rdx,%rax,8), %rdx   # start of remainder y

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0   # accumulate into low qword of ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    jne     .Lscalar_loop

.Lhorizontal_sum:
    # Reduce 4 YMM registers (ymm0-ymm3) to a single scalar in xmm0

    # Step 1: Add high 128 bits to low 128 bits for each YMM -> 4 XMM registers
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Step 2: Horizontal add pairs of XMM registers (xmm0+xmm1, xmm2+xmm3)
    # vhaddpd adds adjacent pairs within a 128-bit lane.
    # xmm0 = [a0+a1, a2+a3], xmm1 = [b0+b1, b2+b3] -> vhaddpd xmm1, xmm0 -> [a0+a1+b0+b1, a2+a3+b2+b3]
    vhaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm3, %xmm2, %xmm2

    # Step 3: Add the two results
    vaddpd  %xmm2, %xmm0, %xmm0   # xmm0 = [sum0+sum1, sum2+sum3]

    # Step 4: Horizontal add the final two doubles
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [total, total]

    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
