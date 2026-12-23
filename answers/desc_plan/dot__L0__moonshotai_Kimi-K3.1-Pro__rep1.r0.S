    .text
    .globl dot
    .type dot, @function
dot:
    # q = n / 4, r = n % 4
    movq    %rdi, %rcx
    shrq    $2, %rcx
    movq    %rdi, %r8
    andq    $3, %r8

    # Four independent double-precision accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %rcx, %rcx
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Lreduce:
    # Add the upper two accumulator lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining two lanes.
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r8, %r8
    je      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
