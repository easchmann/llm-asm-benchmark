    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    vpxor   %ymm2, %ymm2, %ymm2     # carry = 0 in all lanes
    vmovdqa .LC0(%rip), %ymm3       # mask = [0, -1, -1, -1]

    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4 blocks
    je      .Ltail_setup

.Lvec_loop:
    vmovdqu (%rsi), %ymm0           # ymm0 = [a0, a1, a2, a3]
    vpermq  $0x90, %ymm0, %ymm1     # ymm1 = [a0, a0, a1, a2]
    vpand   %ymm3, %ymm1, %ymm1     # ymm1 = [0,  a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, a1+a2, a2+a3]
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # [0, 0, a0, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0     # full prefix within block
    vpaddq  %ymm2, %ymm0, %ymm0     # add broadcast carry
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xFF, %ymm0, %ymm2     # carry = broadcast lane 3
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvec_loop

.Ltail_setup:
    vmovq   %xmm2, %rax             # rax = running sum (0 if no blocks)
    movq    %rdi, %rcx
    andq    $3, %rcx                # rcx = n & 3 (0..3)
    je      .Ldone

.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .p2align 5
.LC0:
    .quad   0, -1, -1, -1

    .section .note.GNU-stack,"",@progbits
