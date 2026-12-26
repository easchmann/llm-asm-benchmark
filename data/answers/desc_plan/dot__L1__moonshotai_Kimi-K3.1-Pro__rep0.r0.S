    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %r8               # remaining element count
    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane accumulator = 0

    cmpq    $4, %r8
    jb      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lvector_loop

.Lreduce:
    # Add lanes 0+2 and 1+3, then add those two partial sums.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r8, %r8
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
