    .text
    .globl dot
    .type dot, @function

dot:
    movq %rdi, %rcx           # rcx = n
    # rsi = x, rdx = y

    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3

    # Main loop: process 16 doubles per iteration
    cmpq $16, %rcx
    jl  .Ltail4

.Lmain:
    vmovapd  0(%rsi), %ymm4
    vmulpd   0(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    vmovapd  32(%rsi), %ymm4
    vmulpd   32(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmovapd  64(%rsi), %ymm4
    vmulpd   64(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2

    vmovapd  96(%rsi), %ymm4
    vmulpd   96(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3

    addq     $128, %rsi
    addq     $128, %rdx
    subq     $16, %rcx
    cmpq     $16, %rcx
    jge      .Lmain

.Ltail4:
    # Handle remaining 4-15 elements in groups of 4
    cmpq $4, %rcx
    jl  .Lscalar

.Ltail4_loop:
    vmovapd  0(%rsi), %ymm4
    vmulpd   0(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    addq     $32, %rsi
    addq     $32, %rdx
    subq     $4, %rcx
    cmpq     $4, %rcx
    jge      .Ltail4_loop

.Lscalar:
    # Handle remaining 1-3 elements scalar
    cmpq $1, %rcx
    jl  .Lhsum

.Lscalar_loop:
    vmovsd   0(%rsi), %xmm4
    vmulsd   0(%rdx), %xmm4, %xmm4
    vaddsd   %xmm4, %xmm0, %xmm0
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    cmpq     $1, %rcx
    jge      .Lscalar_loop

.Lhsum:
    # Horizontal sum: reduce 4 YMM accumulators to a single double
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm3, %ymm3
    vaddpd   %ymm3, %ymm0, %ymm0
    # ymm0 = element-wise sum of all four accumulators (8 doubles)
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    # xmm0 = [s0, s1, s2, s3]
    # Reduce 4 doubles to 1
    vpermilpd $0xB1, %xmm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    # xmm0 = [s0+s1, s0+s1, s2+s3, s2+s3]
    vshufpd  $0x01, %xmm0, %xmm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    # xmm0[0] = s0+s1+s2+s3 = final answer

    ret

    .size dot, .-dot
