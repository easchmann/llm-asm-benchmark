    .text
    .globl nrm2
    .cpu corei7-avx2
nrm2:
    # rdi = n, rsi = x
    mov %rdi, %rax
    mov %rax, %rcx
    and $3, %rcx          # remainder = n % 4
    shr $2, %rax          # batches = n / 4

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0

    test %rax, %rax
    jz .Lremainder

    # process 4 doubles at a time
    mov %rax, %rdx        # loop counter
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    dec %rdx
    jnz .Lloop4

    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lremainder:
    test %rcx, %rcx
    jz .Lsqrt
    mov %rcx, %rdx
.Lrem_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    dec %rdx
    jnz .Lrem_loop

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret
