.text
.globl nrm2
.type nrm2,@function

nrm2:
    # rdi = n, rsi = x
    xorpd   %xmm0, %xmm0        # accumulator vector (sum of squares)
    xorpd   %xmm1, %xmm1
    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator for AVX path

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    movq    %rdi, %rdx
    andq    $3, %rdx            # rdx = n % 4

    testq   %rcx, %rcx
    jz      .Lscalar_setup

.Lavx_loop:
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lavx_loop

    # horizontal sum of ymm2 into xmm0
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm0
    haddpd  %xmm0, %xmm0

.Lscalar_setup:
    testq   %rdx, %rdx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lscalar_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2,.-nrm2
