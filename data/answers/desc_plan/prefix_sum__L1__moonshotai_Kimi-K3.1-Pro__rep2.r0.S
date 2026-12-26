    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of complete four-element blocks

    vpxor   %ymm0, %ymm0, %ymm0     # running sum, broadcast to all lanes
    vpxor   %ymm3, %ymm3, %ymm3     # zero vector

    testq   %rcx, %rcx
    jz      .Lscalar_setup

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi), %ymm1           # [x0, x1, x2, x3]

    # Prefix sums within each 128-bit lane:
    # [x0, x1, x2, x3] -> [x0, x0+x1, x2, x2+x3]
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    # Add the lower lane's prefix sum to both upper elements.
    vpermq  $0x55, %ymm1, %ymm2     # broadcast element 1
    vpblendd $0xf0, %ymm2, %ymm3, %ymm2
                                    # [0, 0, x0+x1, x0+x1]
    vpaddq  %ymm2, %ymm1, %ymm1

    # Convert block-local prefixes to global prefixes.
    vpaddq  %ymm0, %ymm1, %ymm1
    vmovdqu %ymm1, (%rdx)

    # The last result is the carry for the next block.
    vpermq  $0xff, %ymm1, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_setup:
    vmovq   %xmm0, %rax             # running sum, or zero if no vector blocks
    movq    %rdi, %r8
    andq    $3, %r8                 # remaining element count
    jz      .Ldone

    .p2align 4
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
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
