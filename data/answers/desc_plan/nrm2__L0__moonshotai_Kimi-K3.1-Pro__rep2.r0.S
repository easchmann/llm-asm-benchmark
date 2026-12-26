    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    vxorpd      %ymm0, %ymm0, %ymm0
    movq        %rdi, %rcx

.Lvector_loop:
    cmpq        $4, %rcx
    jl          .Lreduce

    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm1, %ymm1, %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    addq        $32, %rsi
    subq        $4, %rcx
    jmp         .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    testq       %rcx, %rcx
    jz          .Lsqrt

.Lscalar_loop:
    vmovsd      (%rsi), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    addq        $8, %rsi
    decq        %rcx
    jnz         .Lscalar_loop

.Lsqrt:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
