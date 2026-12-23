    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator (4 lanes)
    vxorpd  %xmm2, %xmm2, %xmm2        # scalar accumulator (tail)

    mov     %rdi, %rcx
    shr     $2, %rcx                   # rcx = n / 4  (n >= 1, non-negative)
    jz      .Ltail_setup

    .p2align 4
.Lloop:
    vmovupd (%rsi), %ymm1
    add     $32, %rsi
    vmulpd  %ymm1, %ymm1, %ymm1        # squares
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    dec     %rcx
    jnz     .Lloop

.Ltail_setup:
    mov     %rdi, %rcx
    and     $3, %rcx                   # rcx = n % 4
    jz      .Lhsum

    .p2align 4
.Ltail:
    vmovsd  (%rsi), %xmm1
    add     $8, %rsi
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    dec     %rcx
    jnz     .Ltail

.Lhsum:
    # horizontal sum of ymm0 into low double of xmm0
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0        # [a+c, b+d]
    vunpckhpd %xmm0, %xmm0, %xmm1      # xmm1 low = b+d
    vaddsd  %xmm1, %xmm0, %xmm0        # a+b+c+d
    vaddsd  %xmm2, %xmm0, %xmm0        # add tail sum
    vsqrtsd %xmm0, %xmm0, %xmm0        # Euclidean norm
    vzeroupper
    ret
    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
