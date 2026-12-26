    .text
    .globl dot
    .p2align 4
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0.0

    cmpq $4, %rdi
    jl .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

    # reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    testq %rdi, %rdi
    jle   .Ldone
.Lscalar_iter:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rdi
    jg     .Lscalar_iter
.Ldone:
    ret
