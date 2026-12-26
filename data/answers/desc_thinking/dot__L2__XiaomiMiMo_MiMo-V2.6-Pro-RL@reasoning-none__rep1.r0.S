    .text
    .globl dot
    .type dot, @function
dot:
    endbr64
    vxorpd %ymm0, %ymm0, %ymm0
    cmpq $4, %rdi
    jl .Lscalar
.Lvector:
    vmovupd (%rsi), %ymm1
    vmulpd (%rdx), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector
.Ltail:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    testq %rdi, %rdi
    jle .Ldone
.Lscalar:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rdi
    jg .Lscalar
.Ldone:
    vzeroupper
    retq
    .size dot, .-dot
