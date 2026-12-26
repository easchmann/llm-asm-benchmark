    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # r8 = n % 4 (scalar tail length), rdi = n / 4.
    movq    %rdi, %r8
    andl    $3, %r8d
    xorl    %eax, %eax
    shrq    $2, %rdi
    jz      .Ltail

    # ymm0 holds the preceding sum, broadcast to all four qwords.
    vpxor   %ymm0, %ymm0, %ymm0

    .p2align 4
.Lvector_loop:
    # Form the inclusive prefix sum of four input elements.
    vmovdqu (%rsi), %ymm1             # [a, b, c, d]
    vpslldq $8, %ymm1, %ymm2          # [0, a, 0, c] within 128-bit lanes
    vpaddq  %ymm2, %ymm1, %ymm1       # [a, a+b, c, c+d]

    vpermq  $0x55, %ymm1, %ymm2       # Broadcast a+b.
    vperm2i128 $0x08, %ymm2, %ymm2, %ymm2
                                      # [0, 0, a+b, a+b]
    vpaddq  %ymm2, %ymm1, %ymm1       # Local four-element prefix sum.
    vpaddq  %ymm0, %ymm1, %ymm1       # Add the preceding sum.

    vmovdqu %ymm1, (%rdx)
    vpermq  $0xff, %ymm1, %ymm0       # Broadcast the new running sum.

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lvector_loop

    vmovq   %xmm0, %rax               # Scalar running sum for the tail.

.Ltail:
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
