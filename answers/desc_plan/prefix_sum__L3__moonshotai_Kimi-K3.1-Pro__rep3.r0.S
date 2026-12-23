.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RCX = number of complete four-element blocks, RDI = tail length.
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andl    $3, %edi

    # YMM3 is the replicated carry; YMM4 remains zero for the blend.
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4

    testq   %rcx, %rcx
    je      .Lvector_done

.p2align 4
.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    # Within each 128-bit half, form [x0, x0+x1] and [x2, x2+x3].
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Broadcast x0+x1, then retain it only in the upper two lanes.
    vpermq  $0x55, %ymm0, %ymm1
    vpblendd $0xf0, %ymm1, %ymm4, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    # Add the carry from all preceding blocks and store this block.
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    # Replicate the total through this block for the next iteration.
    vpermq  $0xff, %ymm0, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Lvector_done:
    # The low lane is the carry, or zero if no vector block was processed.
    vmovq   %xmm3, %rax

    testq   %rdi, %rdi
    je      .Ldone

.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
