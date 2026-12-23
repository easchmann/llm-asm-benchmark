    .text
    .p2align 4
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi   = n
    #   rsi   = q
    #   xmm0  = dx
    #   xmm1  = cfl

    xorpd   %xmm6, %xmm6              # maxrate = 0.0
    movapd  %xmm1, %xmm7              # preserve cfl

    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm0, %xmm1              # xmm1 = 1.0 / dx

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm5               # low-double absolute-value mask

.Lcell_loop:
    movsd   8(%rsi), %xmm2            # x-velocity
    andpd   %xmm5, %xmm2              # xmm2 = |u|

    movsd   32(%rsi), %xmm3           # pressure
    mulsd   40(%rsi), %xmm3           # gamma * p
    divsd   (%rsi), %xmm3             # gamma * p / rho
    sqrtsd  %xmm3, %xmm3              # sound speed

    addsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2              # rate = (...) * (1 / dx)

    comisd  %xmm6, %xmm2
    jbe     .Lrate_not_greater        # also ignores an unordered rate
    movsd   %xmm2, %xmm6              # maxrate = rate

.Lrate_not_greater:
    addq    $56, %rsi                 # advance by 7 doubles
    decq    %rdi
    jne     .Lcell_loop

    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm6
    jp      .Ldivide
    je      .Lreturn_dbl_max

.Ldivide:
    movapd  %xmm7, %xmm0
    divsd   %xmm6, %xmm0              # cfl / maxrate
    ret

.Lreturn_dbl_max:
    movsd   .LC_dbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LC_one:
    .quad   0x3ff0000000000000        # 1.0
.LC_dbl_max:
    .quad   0x7fefffffffffffff        # DBL_MAX

    .section .note.GNU-stack,"",@progbits
