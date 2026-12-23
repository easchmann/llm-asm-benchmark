    .text
    .p2align 4
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorq    %rcx, %rcx              # i = 0
    vpxor   %xmm6, %xmm6, %xmm6     # running sum, broadcast to all lanes = 0

    movq    %rdi, %r8
    andq    $-4, %r8                # n_vec = n rounded down to a multiple of 4
    je      .Ltail_setup
    vpxor   %xmm5, %xmm5, %xmm5     # constant zero for blend

.Lvector_loop:
    vmovdqu (%rsi, %rcx, 8), %ymm0  # x = [a0, a1 | a2, a3]
    vpslldq $8, %ymm0, %ymm1        # [0, a0 | 0, a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1 | a2, a2+a3]
    vpermq  $0x50, %ymm0, %ymm1     # [y0, y0, y1, y1]
    vblendpd $0x0c, %ymm1, %ymm5, %ymm1 # [0, 0, a0+a1, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, +a2, +a2+a3]
    vpaddq  %ymm6, %ymm0, %ymm0     # add incoming running sum
    vmovdqu %ymm0, (%rdx, %rcx, 8)
    vpermq  $0xff, %ymm0, %ymm6     # broadcast new running sum (lane 3)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

.Ltail_setup:
    vmovq   %xmm6, %rax             # scalar running sum
    vzeroupper

.Ltail_loop:
    cmpq    %rdi, %rcx
    je      .Ldone
    movq    (%rsi, %rcx, 8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx, %rcx, 8)
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack, "", @progbits
