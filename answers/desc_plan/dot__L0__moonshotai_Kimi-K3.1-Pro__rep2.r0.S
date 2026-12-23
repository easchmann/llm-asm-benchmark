    .text
    .globl dot
    .type dot, @function
dot:
    # YMM0 holds four independent accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx              # i = 0

    # R8 = n rounded down to a multiple of four.
    movq    %rdi, %r8
    andq    $-4, %r8

.Lvector_test:
    cmpq    %r8, %rcx
    jge     .Lreduce

    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvector_test

.Lreduce:
    # Add the upper two accumulator lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining high lane to the low lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Ltail_test

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
