.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    movq    %rdi, %rcx
    vpxor   %ymm3, %ymm3, %ymm3

    cmpq    $4, %rcx
    jb      .Ltail_setup

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    /* [a, b, c, d] -> [a, a+b, c, c+d] */
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Broadcast a+b, then form [0, 0, a+b, a+b]. */
    vpermq  $0x55, %ymm0, %ymm1
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Add the sum preceding this block and store the results. */
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    /* Broadcast the sum through the last element of this block. */
    vpermq  $0xff, %ymm0, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvector_loop

.Ltail_setup:
    testq   %rcx, %rcx
    jz      .Ldone
    vmovq   %xmm3, %rax

    .p2align 4
.Lscalar_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
