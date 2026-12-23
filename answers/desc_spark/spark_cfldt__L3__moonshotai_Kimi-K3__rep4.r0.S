# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
#   returns in xmm0
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2      # xmm2 = 1.0
    divsd   %xmm0, %xmm2              # xmm2 = 1/dx
    xorpd   %xmm3, %xmm3              # xmm3 = running max of (|vx| + cs) = 0
    movsd   .LC_abs(%rip), %xmm4      # mask to clear the sign bit

.Lcell_loop:
    movsd   8(%rsi), %xmm6            # x-velocity          q[7i+1]
    andpd   %xmm4, %xmm6              # |vx|
    movsd   32(%rsi), %xmm7           # pressure            q[7i+4]
    mulsd   40(%rsi), %xmm7           # gamma * pressure    q[7i+5]
    divsd   (%rsi), %xmm7             # (gamma*p)/density   q[7i+0]
    sqrtsd  %xmm7, %xmm7              # sound speed
    addsd   %xmm7, %xmm6              # |vx| + cs
    maxsd   %xmm6, %xmm3              # update running maximum
    add     $56, %rsi                 # advance by 7 doubles
    dec     %rdi
    jne     .Lcell_loop

    mulsd   %xmm2, %xmm3              # max rate = max speed * (1/dx)
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3              # max rate == 0.0 ?
    je      .Lreturn_dbl_max
    divsd   %xmm3, %xmm1              # cfl / max rate
    movapd  %xmm1, %xmm0
    ret

.Lreturn_dbl_max:
    movsd   .LC_dbl_max(%rip), %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_one:
    .double 1.0
.LC_dbl_max:
    .quad   0x7fefffffffffffff        # DBL_MAX
.LC_abs:
    .quad   0x7fffffffffffffff        # absolute-value mask

    .section .note.GNU-stack,"",@progbits
