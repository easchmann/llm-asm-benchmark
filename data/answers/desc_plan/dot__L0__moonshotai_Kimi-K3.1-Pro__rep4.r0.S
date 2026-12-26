    .text
    .globl dot
    .type dot, @function
dot:
    # RDI = n, RSI = x, RDX = y
    movq    %rdi, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0       # Four zero accumulators

.Lvector_loop:
    cmpq    $4, %rcx
    jb      .Lreduce

    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # Add the upper and lower 128-bit halves, then their two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_tail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
