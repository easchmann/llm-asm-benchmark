    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # RAX = i, RCX = n rounded down to a multiple of four.
    xorl    %eax, %eax
    movq    %rdi, %rcx
    andq    $-4, %rcx

    # YMM2 = carry replicated in all lanes; YMM3 = zero.
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    testq   %rcx, %rcx
    je      .Ltail_check

    .p2align 4
.Lvector_loop:
    # Load [x0, x1, x2, x3].
    vmovdqu (%rsi,%rax,8), %ymm0

    # Form [x0, x0+x1, x2, x2+x3].
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Replicate x0+x1, then retain it only in the high 128 bits,
    # producing [0, 0, x0+x1, x0+x1].
    vpermq  $0x55, %ymm0, %ymm1
    vpblendd $0x0f, %ymm3, %ymm1, %ymm1

    # Complete the four local prefix sums and add the incoming carry.
    vpaddq  %ymm1, %ymm0, %ymm0
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rax,8)

    # Replicate the last prefix as the carry for the next block.
    vpermq  $0xff, %ymm0, %ymm2

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvector_loop

.Ltail_check:
    cmpq    %rdi, %rax
    je      .Ldone

    # Every carry lane is identical; its low lane is the scalar sum.
    vmovq   %xmm2, %r8

    .p2align 4
.Lscalar_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
