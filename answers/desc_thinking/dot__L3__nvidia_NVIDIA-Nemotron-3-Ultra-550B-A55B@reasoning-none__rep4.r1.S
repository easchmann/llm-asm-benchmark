.text
.globl dot
.type dot, @function
.align 16

dot:
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    xorpd   %xmm0, %xmm0          # sum[0:1] = 0
    xorpd   %xmm1, %xmm1          # sum[2:3] = 0
    xorpd   %xmm2, %xmm2          # sum[4:5] = 0
    xorpd   %xmm3, %xmm3          # sum[6:7] = 0
    xorpd   %xmm4, %xmm4          # sum[8:9] = 0
    xorpd   %xmm5, %xmm5          # sum[10:11] = 0
    xorpd   %xmm6, %xmm6          # sum[12:13] = 0
    xorpd   %xmm7, %xmm7          # sum[14:15] = 0

    movq    %rdi, %rax
    shrq    $4, %rax              # number of 16-element chunks
    testq   %rax, %rax
    je      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm8
    vmovupd 32(%rsi), %ymm9
    vmovupd 64(%rsi), %ymm10
    vmovupd 96(%rsi), %ymm11
    vmovupd (%rdx), %ymm12
    vmovupd 32(%rdx), %ymm13
    vmovupd 64(%rdx), %ymm14
    vmovupd 96(%rdx), %ymm15

    vfmadd231pd %ymm12, %ymm8, %ymm0
    vfmadd231pd %ymm13, %ymm9, %ymm1
    vfmadd231pd %ymm14, %ymm10, %ymm2
    vfmadd231pd %ymm15, %ymm11, %ymm3

    vmovupd 128(%rsi), %ymm8
    vmovupd 160(%rsi), %ymm9
    vmovupd 192(%rsi), %ymm10
    vmovupd 224(%rsi), %ymm11
    vmovupd 128(%rdx), %ymm12
    vmovupd 160(%rdx), %ymm13
    vmovupd 192(%rdx), %ymm14
    vmovupd 224(%rdx), %ymm15

    vfmadd231pd %ymm12, %ymm8, %ymm4
    vfmadd231pd %ymm13, %ymm9, %ymm5
    vfmadd231pd %ymm14, %ymm10, %ymm6
    vfmadd231pd %ymm15, %ymm11, %ymm7

    addq    $256, %rsi
    addq    $256, %rdx
    decq    %rax
    jne     .Lvector_loop

.Lremainder:
    movq    %rdi, %rax
    andq    $15, %rax             # remaining elements (0-15)
    je      .Lhorizontal_sum

    leaq    (%rsi,%rax,8), %rsi   # end of x
    leaq    (%rdx,%rax,8), %rdx   # end of y
    negq    %rax
    leaq    (%rsi,%rax,8), %rsi   # start of remainder
    leaq    (%rdx,%rax,8), %rdx   # start of remainder

.Lscalar_loop:
    vmovsd  (%rsi), %xmm8
    vmulsd  (%rdx), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    jne     .Lscalar_loop

.Lhorizontal_sum:
    # Sum ymm0..ymm7 horizontally
    vextractf128 $1, %ymm0, %xmm8
    vaddpd  %xmm8, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm8
    vaddpd  %xmm8, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm8
    vaddpd  %xmm8, %xmm3, %xmm3
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vextractf128 $1, %ymm5, %xmm8
    vaddpd  %xmm8, %xmm5, %xmm5
    vextractf128 $1, %ymm6, %xmm8
    vaddpd  %xmm8, %xmm6, %xmm6
    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7

    vhaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm7, %xmm6, %xmm6

    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm6, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0

    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0
    ret

.Lreturn_zero:
    xorpd   %xmm0, %xmm0
    ret

.size dot, .-dot
