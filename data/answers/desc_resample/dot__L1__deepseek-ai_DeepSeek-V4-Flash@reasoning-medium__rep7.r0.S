    .text
    .globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rcx
    shrq $2, %rcx
    movq %rdi, %r8
    andq $3, %r8
    test %rcx, %rcx
    jz .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvec_loop

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail:
    test %r8, %r8
    jz .Ldone
.Ltail_loop:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
