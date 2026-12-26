    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # n4 = floor(n / 4) * 4

    vpxor   %ymm0, %ymm0, %ymm0     # running sum = 0
    vpxor   %ymm3, %ymm3, %ymm3     # permanent zero vector

.Lvector_loop:
    cmpq    %rcx, %rax
    jge     .Lvector_done

    vmovdqu (%rsi, %rax, 8), %ymm1  # x0, x1, x2, x3

    # Prefix sums within each 128-bit lane:
    # x0, x0+x1, x2, x2+x3
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    # Add x0+x1 to both qwords of the upper 128-bit lane.
    vpermq  $0x55, %ymm1, %ymm2
    vpblendd $0xf0, %ymm2, %ymm3, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    # Add the sum of all preceding blocks and store the results.
    vpaddq  %ymm0, %ymm1, %ymm1
    vmovdqu %ymm1, (%rdx, %rax, 8)

    # Broadcast the new running sum for the next iteration.
    vpermq  $0xff, %ymm1, %ymm0

    addq    $4, %rax
    jmp     .Lvector_loop

.Lvector_done:
    cmpq    %rdi, %rax
    je      .Lfinish

    vmovq   %xmm0, %r8              # scalar running sum

.Lscalar_loop:
    addq    (%rsi, %rax, 8), %r8
    movq    %r8, (%rdx, %rax, 8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Lfinish:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
