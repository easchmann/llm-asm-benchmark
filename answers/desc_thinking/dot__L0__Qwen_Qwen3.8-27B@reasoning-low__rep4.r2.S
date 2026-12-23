    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return: xmm0

    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1

    mov %rdi, %rcx
    and $7, %rcx
    shr $3, %rdi

.Lmain:
    vmovupd 0(%rsi), %ymm2
    vmovupd 0(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    add $64, %rsi
    add $64, %rdx
    dec %rdi
    jne .Lmain

    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Remainder: scalar multiply-accumulate
    test %rcx, %rcx
    jz .Ldone

.Lrem:
    vmovsd (%rsi), %xmm2
    vmulsd (%rdx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jne .Lrem

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
    .section .note.GNU-stack,"",@progbits
