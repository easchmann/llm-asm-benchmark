    .text
    .globl prefix_sum
    .type prefix_sum, @function
    .p2align 4
prefix_sum:
    # RDI = n, RSI = a, RDX = out
    # R8 = element index, R9 = n rounded down to a multiple of four
    xorl    %r8d, %r8d
    movq    %rdi, %r9
    andq    $-4, %r9

    # YMM2 = zero, YMM3 = broadcast running sum
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    testq   %r9, %r9
    je      .Ltail_setup

    .p2align 4
.Lvector_loop:
    # YMM0 = [a0, a1, a2, a3]
    vmovdqu (%rsi, %r8, 8), %ymm0

    # YMM1 = [0, a0, 0, a2]
    vpslldq $8, %ymm0, %ymm1

    # YMM0 = [a0, a0+a1, a2, a2+a3]
    vpaddq  %ymm1, %ymm0, %ymm0

    # Broadcast a0+a1, then retain it only in the upper two lanes.
    vpermq  $0x55, %ymm0, %ymm1
    vpblendd $0xf0, %ymm1, %ymm2, %ymm1

    # Complete the in-block prefix sum.
    vpaddq  %ymm1, %ymm0, %ymm0

    # Add the sum preceding this block to every lane.
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx, %r8, 8)

    # Broadcast the new running sum from lane 3.
    vpermq  $0xff, %ymm0, %ymm3

    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lvector_loop

.Ltail_setup:
    # Low lane is the running sum, or zero if no vector block ran.
    vmovq   %xmm3, %rcx

    cmpq    %rdi, %r8
    jae     .Ldone

.Ltail_loop:
    addq    (%rsi, %r8, 8), %rcx
    movq    %rcx, (%rdx, %r8, 8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
