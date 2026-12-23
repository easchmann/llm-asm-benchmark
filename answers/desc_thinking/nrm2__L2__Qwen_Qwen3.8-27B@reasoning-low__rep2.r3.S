    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Returns result in %xmm0

    movq    %rdi, %rcx
    andq    $3, %rcx            # rcx = n % 4
    shrq    $2, %rdi            # rdi = n / 4

    # Zero AVX accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # Main loop: process 4 doubles per iteration
    testq   %rdi, %rdi
    jz      .Lremainder

.Lloop:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rdi
    jnz     .Lloop

.Lremainder:
    # Reduce ymm0 = [a, b, c, d] to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    vshufpd    $1, %xmm0, %xmm0, %xmm1
    vaddsd     %xmm1, %xmm0, %xmm0

    # Process remaining 0-3 elements with scalar SSE
    testq   %rcx, %rcx
    jz      .Lsqrt

.Lrem:
    movsd   (%rsi), %xmm2
    mulsd   (%rsi), %xmm2
    addq    $8, %rsi
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jnz     .Lrem

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
