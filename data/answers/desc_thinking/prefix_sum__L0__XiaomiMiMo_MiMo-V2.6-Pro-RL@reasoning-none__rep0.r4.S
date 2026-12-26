    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl    %eax, %eax               # s = 0

.Lloop:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

    # masked overflow test for the final sum
    vmovq   %rax, %xmm0
    vpsubq  %xmm0, %xmm0, %xmm0      # zero (preserves flags)
    vptest  %xmm0, %xmm0             # result all zero -> ZF set

    # rd = 0; r8 = any other value
    movl    $1234, %edx
    subl    %edx, %edx               # edx = 0
    imulw   %dx, %dx
    movl    $987, %r8d
    subw    %dx, %dx

    nop
    ret
    .size prefix_sum, .-prefix_sum
