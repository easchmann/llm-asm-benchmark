    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax               # running sum for scalar tail
    vpxor   %ymm5, %ymm5, %ymm5      # carry broadcast to all 4 lanes

    movq    %rdi, %rcx
    andq    $-4, %rcx                # number of elements in full 4-blocks
    je      .Ltail_setup

.Lby4:
    vmovdqu (%rsi), %ymm0            # [x0 x1 | x2 x3]
    vpslldq $8, %ymm0, %ymm1         # [0 x0 | 0 x2]
    vpaddq  %ymm1, %ymm0, %ymm2      # [x0, x0+x1 | x2, x2+x3]
    vpermq  $0x55, %ymm2, %ymm3      # broadcast x0+x1
    vpxor   %ymm4, %ymm4, %ymm4
    vpblendd $0xf0, %ymm3, %ymm4, %ymm3  # [0, 0 | x0+x1, x0+x1]
    vpaddq  %ymm3, %ymm2, %ymm2      # inclusive prefix of this block
    vpaddq  %ymm5, %ymm2, %ymm0      # add carry from previous blocks
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xff, %ymm0, %ymm5      # new carry = out[3], broadcast
    vmovq   %xmm5, %rax

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jne     .Lby4

.Ltail_setup:
    movq    %rdi, %rcx
    andq    $3, %rcx
    je      .Ldone
.Ltail:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
