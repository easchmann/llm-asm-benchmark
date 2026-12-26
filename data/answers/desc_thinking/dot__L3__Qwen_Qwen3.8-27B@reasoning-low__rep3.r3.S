    .globl dot
    .text
    .p2align 4

dot:
    # Arguments: rdi = n, rsi = x, rdx = y
    # Return: xmm0 = dot product

    # Zero 256-bit accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # r9 = n & ~8  (number of elements in main loop, multiple of 8)
    movq    %rdi, %r9
    shrq    $3, %r9
    shlq    $3, %r9

    # r10 = n - r9  (remainder count, 0..7)
    movq    %rdi, %r10
    subq    %r9, %r10

    # Main loop: process 8 doubles per iteration
    movq    %r9, %rcx

.Lmain_loop:
    testq   %rcx, %rcx
    jle     .Lreduce
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Lmain_loop

.Lreduce:
    # Reduce 2 YMM accumulators into a single double in xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    # Scalar remainder: r10 elements
.Lremainder:
    testq   %r10, %r10
    jle     .Ldone
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r10
    jmp     .Lremainder

.Ldone:
    ret
