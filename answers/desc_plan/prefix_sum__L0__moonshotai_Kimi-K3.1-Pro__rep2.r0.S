    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # R9 = n rounded down to a multiple of four.
    movq    %rdi, %r9
    andq    $-4, %r9

    xorl    %ecx, %ecx              # RCX = element index i
    vpxor   %ymm2, %ymm2, %ymm2     # broadcast running sum, initially zero
    vpxor   %ymm3, %ymm3, %ymm3     # zero vector

    testq   %r9, %r9
    je      .Lafter_vector

    .p2align 4
.Lvector_loop:
    # YMM0 = [x0, x1, x2, x3].
    vmovdqu (%rsi, %rcx, 8), %ymm0

    # Within each 128-bit lane, shift by one 64-bit element:
    # YMM1 = [0, x0, 0, x2].
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    # YMM0 = [x0, x0+x1, x2, x2+x3].

    # Broadcast x0+x1, then retain it only in the upper 128-bit lane.
    vpermq  $0x55, %ymm0, %ymm1
    vpblendd $0xf0, %ymm1, %ymm3, %ymm1
    # YMM1 = [0, 0, x0+x1, x0+x1].

    vpaddq  %ymm1, %ymm0, %ymm0     # local inclusive prefix sums
    vpaddq  %ymm2, %ymm0, %ymm0     # include all preceding elements

    vmovdqu %ymm0, (%rdx, %rcx, 8)

    # Broadcast the last result for use by the next four-element group.
    vpermq  $0xff, %ymm0, %ymm2

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jne     .Lvector_loop

.Lafter_vector:
    # Low element of YMM2 is the sum preceding element RCX, or zero if
    # no vector iteration was performed.
    vmovq   %xmm2, %r8

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movq    (%rsi, %rcx, 8), %rax
    addq    %rax, %r8
    movq    %r8, (%rdx, %rcx, 8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
