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
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar remainder sum = 0

    movq    %rdi, %rax
    shrq    $4, %rax              # number of 16-element chunks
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

    # Point to start of remainder block (rsi/rdx already advanced by vector loop)
    leaq    (%rsi,%rax,8), %rsi   # end of x remainder
    leaq    (%rdx,%rax,8), %rdx   # end of y remainder
    negq    %rax
    leaq    (%rsi,%rax,8), %rsi   # start of x remainder
    leaq    (%rdx,%rax,8), %rdx   # start of y remainder

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5   # accumulate into xmm5 (dedicated scalar accumulator)
    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    jne     .Lscalar_loop

.Lhorizontal_sum:
    # Reduce ymm0: add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0   # xmm0 = [lane0+lane2, lane1+lane3]
    # Add scalar remainder sum to low lane of xmm0 (ymm0 upper is now dead)
    vaddsd  %xmm5, %xmm0, %xmm0

    # Reduce ymm1
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1

    # Reduce ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    # Horizontal add pairs of XMM registers
    vhaddpd %xmm1, %xmm0, %xmm0   # xmm0 = [sum0+sum1, sum2+sum3] from ymm0,ymm1
    vhaddpd %xmm3, %xmm2, %xmm2   # xmm2 = [sum0+sum1, sum2+sum3] from ymm2,ymm3

    # Add the two results
    vaddpd  %xmm2, %xmm0, %xmm0   # xmm0 = [sum0+sum1+sum2+sum3, ...]

    # Horizontal add the final two doubles
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [total, total]

    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
