.text
.globl nrm2
.type nrm2,@function
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rcx
    cmpq $4, %rcx
    jl .Lremainder_setup

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lvec_loop

.Lremainder_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

    testq %rcx, %rcx
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
