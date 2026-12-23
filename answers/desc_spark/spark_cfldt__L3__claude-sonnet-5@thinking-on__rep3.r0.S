    .section .rodata
    .align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .align 8
dblmax:
    .quad 0x7FEFFFFFFFFFFFFF

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movq    %rdi, %rdx        # rdx = loop counter
    movq    %rsi, %rcx        # rcx = pointer into q
    pxor    %xmm2, %xmm2      # xmm2 = running max of (|vx| + cs)

.Lloop:
    movsd   (%rcx), %xmm3     # rho
    movsd   8(%rcx), %xmm4    # vx
    movsd   32(%rcx), %xmm5   # p
    movsd   40(%rcx), %xmm6   # gamma

    mulsd   %xmm5, %xmm6      # xmm6 = gamma*p
    divsd   %xmm3, %xmm6      # xmm6 = gamma*p/rho
    sqrtsd  %xmm6, %xmm6      # xmm6 = cs

    andpd   abs_mask(%rip), %xmm4  # xmm4 = |vx|

    addsd   %xmm4, %xmm6      # xmm6 = |vx| + cs
    maxsd   %xmm6, %xmm2      # xmm2 = max(xmm2, xmm6)

    addq    $56, %rcx         # advance by 7 doubles
    decq    %rdx
    jnz     .Lloop

    mulsd   %xmm0, %xmm1      # xmm1 = cfl*dx

    pxor    %xmm7, %xmm7
    ucomisd %xmm7, %xmm2      # compare xmm2 with 0
    je      .Lzero

    divsd   %xmm2, %xmm1      # xmm1 = (cfl*dx) / maxsum
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, . - spark_cfldt
