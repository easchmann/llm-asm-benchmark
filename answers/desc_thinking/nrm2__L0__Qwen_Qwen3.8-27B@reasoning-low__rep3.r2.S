    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    movq   %rdi, %r10
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

.Lmain:
    cmpq   $8, %r10
    jb     .Ltail
    vmovapd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovapd 32(%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq   $64, %rsi
    subq   $8, %r10
    jmp    .Lmain

.Ltail:
    testq  %r10, %r10
    jle    .Lreduce
    cmpq   $4, %r10
    jl     1f
    vmovapd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq   $32, %rsi
    subq   $4, %r10
1:
    testq  %r10, %r10
    jle    .Lreduce
    cmpq   $2, %r10
    jl     2f
    vmovlpd (%rsi), %xmm0
    vmulpd  %xmm0, %xmm0, %xmm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq   $16, %rsi
    subq   $2, %r10
2:
    testq  %r10, %r10
    jle    .Lreduce
    vmovsd (%rsi), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vaddpd %ymm0, %ymm2, %ymm2

.Lreduce:
    vaddpd       %ymm2, %ymm3, %ymm3
    vextractf128 $1, %ymm3, %xmm0
    vaddpd       %xmm0, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vsqrtsd      %xmm3, %xmm3, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
