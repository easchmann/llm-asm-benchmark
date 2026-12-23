    .globl nrm2
    .type nrm2, @function
nrm2:
    xorl %ecx, %ecx
    movq %rdi, %rax
    andq $-4, %rax

    vpxor %ymm0, %ymm0, %ymm0

    cmpq $4, %rax
    jl .Lskip_vector

.Lvector_loop:
    leaq (%rsi, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rcx, %rax
    jne .Lvector_loop

.Lskip_vector:
    # Reduce 4 lanes of ymm0 to 1 lane in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %ymm0, %ymm0
    vshufpd $0x1, %ymm0, %ymm0, %xmm1
    vaddpd %xmm1, %ymm0, %ymm0
    vmovlpd %xmm0, %xmm0

    cmpq %rcx, %rdi
    je .Ldone

.Lscalar_loop:
    vmovsd (%rsi, %rcx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    cmpq %rcx, %rdi
    jl .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
