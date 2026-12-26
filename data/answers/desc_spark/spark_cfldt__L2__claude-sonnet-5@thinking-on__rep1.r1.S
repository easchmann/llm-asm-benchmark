    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    # Arguments (SysV AMD64):
    #   rdi = n
    #   rsi = q
    #   xmm0 = dx
    #   xmm1 = cfl
    movsd   %xmm1, %xmm3            # xmm3 = cfl (save)
    movsd   .LC_one(%rip), %xmm4
    divsd   %xmm0, %xmm4            # xmm4 = 1.0 / dx = lambda
    pxor    %xmm2, %xmm2            # xmm2 = Rmax = 0.0

    movsd   .LC_absmask(%rip), %xmm9 # abs mask loaded into register (no alignment requirement)

    mov     %rdi, %rcx              # rcx = n (n >= 1 guaranteed)

.Lloop:
    movsd   (%rsi), %xmm5           # rho
    movsd   8(%rsi), %xmm6          # u
    movsd   32(%rsi), %xmm7         # p
    movsd   40(%rsi), %xmm8         # gamma

    mulsd   %xmm7, %xmm8            # gamma*p
    divsd   %xmm5, %xmm8            # a2 = gamma*p/rho
    sqrtsd  %xmm8, %xmm8            # sqrt(a2)

    andpd   %xmm9, %xmm6            # |u|
    addsd   %xmm6, %xmm8            # s = |u| + sqrt(a2)
    mulsd   %xmm4, %xmm8            # R_i = s * lambda

    maxsd   %xmm8, %xmm2            # Rmax = max(Rmax, R_i)

    add     $56, %rsi               # advance to next cell (7 doubles * 8 bytes)
    dec     %rcx
    jnz     .Lloop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lzero

    movsd   %xmm3, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_one:
    .quad 0x3ff0000000000000        # 1.0
.LC_absmask:
    .quad 0x7fffffffffffffff        # abs mask for double
.LC_dblmax:
    .quad 0x7fefffffffffffff        # DBL_MAX
