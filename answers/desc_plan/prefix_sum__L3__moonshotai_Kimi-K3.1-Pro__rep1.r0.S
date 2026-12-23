.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx                  # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                    # L = 4 * floor(n / 4)

    vpxor   %ymm2, %ymm2, %ymm2         # replicated running sum = 0
    vpxor   %ymm3, %ymm3, %ymm3         # zero vector

.Lvector_test:
    cmpq    %r8, %rcx
    jae     .Lremainder_start

    vmovdqu (%rsi, %rcx, 8), %ymm0      # [a0, a1, a2, a3]

    # Pair sums within each 128-bit half:
    # [a0, a0+a1, a2, a2+a3]
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Form [0, 0, a0+a1, a0+a1].
    vpermq  $0x55, %ymm0, %ymm1
    vpblendd $0xf0, %ymm1, %ymm3, %ymm1

    # Inclusive prefix sums within this four-element block.
    vpaddq  %ymm1, %ymm0, %ymm0

    # Add the running sum from all preceding blocks, then store.
    vpaddq  %ymm2, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx, %rcx, 8)

    # Replicate the last prefix for use by the next block.
    vpermq  $0xff, %ymm0, %ymm2

    addq    $4, %rcx
    jmp     .Lvector_test

.Lremainder_start:
    vmovq   %xmm2, %rax                 # running sum, or zero if no blocks ran

.Lremainder_test:
    cmpq    %rdi, %rcx
    jae     .Ldone

    addq    (%rsi, %rcx, 8), %rax
    movq    %rax, (%rdx, %rcx, 8)
    incq    %rcx
    jmp     .Lremainder_test

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
