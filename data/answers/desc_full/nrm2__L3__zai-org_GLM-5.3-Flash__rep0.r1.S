    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = pointer to x, result in xmm0
    # vector accumulators (4 lanes each), fully zeroed
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4
    mov     %rdi, %rax
    and     $7, %rax            # remainder count (n mod 8)
    shr     $3, %rdi            # number of 8-double blocks
    test    %rdi, %rdi
    jz      .Lrest

    .p2align 4
.Lloop:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    add     $64, %rsi           # 8 doubles = 64 bytes per block
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    dec     %rdi
    jnz     .Lloop

    vaddpd  %ymm4, %ymm3, %ymm3
.Lrest:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm3, %xmm1, %xmm1     # lanes: [a0+a2, a1+a3]
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = high lane = a1+a3
    vaddsd  %xmm2, %xmm1, %xmm1     # total sum of squares (vector part)

    # scalar remainder (0..7 elements)
    test    %rax, %rax
    jz      .Ldone
.Lremloop:
    movsd   (%rsi), %xmm2
    add     $8, %rsi
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    dec     %rax
    jnz     .Lremloop
.Ldone:
    sqrtsd  %xmm1, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
