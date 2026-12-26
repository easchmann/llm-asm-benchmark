.globl dot
.text
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    cmpq $4, %rdi
    jl .L_tail
    movq %rdi, %rcx
    shrq $2, %rcx
.L_loop:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmovupd 32(%rsi), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmovupd 64(%rsi), %ymm8
    vmovupd 64(%rdx), %ymm9
    vmovupd 96(%rsi), %ymm10
    vmovupd 96(%rdx), %ymm11
    vmulpd %ymm4, %ymm5, %ymm4
    vmulpd %ymm6, %ymm7, %ymm6
    vmulpd %ymm8, %ymm9, %ymm8
    vmulpd %ymm10, %ymm11, %ymm10
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm6, %ymm1, %ymm1
    vaddpd %ymm8, %ymm2, %ymm2
    vaddpd %ymm10, %ymm3, %ymm3
    addq $128, %rsi
    addq $128, %rdx
    decq %rcx
    jnz .L_loop
.L_tail:
    movq %rdi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L_reduce
.L_tail_loop:
    vmovsd (%rsi), %xmm4
    vmovsd (%rdx), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .L_tail_loop
.L_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    ret
