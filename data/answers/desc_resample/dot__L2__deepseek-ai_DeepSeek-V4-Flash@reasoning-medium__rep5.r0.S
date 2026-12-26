    .text
    .globl dot
    .type dot, @function
dot:
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    mov %rdi, %r8
    and $3, %r8             # r8 = n % 4

    vpxor %ymm0, %ymm0, %ymm0   # accumulator = 0

    test %rax, %rax
    jz .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .Lvector

    # horizontal reduction of ymm0 to xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
    test %r8, %r8
    jz .Ldone
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %r8
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
