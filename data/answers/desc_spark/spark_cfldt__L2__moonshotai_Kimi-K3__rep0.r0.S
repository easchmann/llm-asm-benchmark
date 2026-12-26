/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Arguments (System V AMD64):
 *   rdi  = n      (>= 1)
 *   rsi  = q      (n cells, 7 doubles each: rho,u,v,w,p,gamma,e)
 *   xmm0 = dx
 *   xmm1 = cfl
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          # xmm2 = lambda = 1/dx
    xorpd   %xmm3, %xmm3          # xmm3 = R* = 0
    xorpd   %xmm4, %xmm4          # xmm4 = cfl*R* = 0
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5             # xmm5 = 0x7fffffffffffffff (fabs mask)

    .p2align 4
.Lloop:
    movsd   32(%rsi), %xmm6       # p        (q[7i+4])
    mulsd   40(%rsi), %xmm6       # gamma*p  (gamma = q[7i+5])
    divsd   (%rsi), %xmm6         # a^2 = gamma*p/rho
    sqrtsd  %xmm6, %xmm6          # a = sqrt(a^2)
    movsd   8(%rsi), %xmm7        # u
    andpd   %xmm5, %xmm7          # |u|
    addsd   %xmm7, %xmm6          # s = |u| + a
    mulsd   %xmm2, %xmm6          # R_i = s*lambda

    movapd  %xmm1, %xmm7
    mulsd   %xmm6, %xmm7          # t = cfl*R_i
    comisd  %xmm4, %xmm7          # cfl*R_i > cfl*R* ?
    jbe     .Lskip
    movapd  %xmm6, %xmm3          # R* = R_i
    movapd  %xmm7, %xmm4          # cfl*R* = t
.Lskip:
    addq    $56, %rsi             # next cell (7 doubles)
    decq    %rdi
    jnz     .Lloop

    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3          # R* == 0 ?
    je      .Ldblmax
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0          # result = cfl / R*
    ret
.Ldblmax:
    movabsq $0x7fefffffffffffff, %rax   # DBL_MAX
    movq    %rax, %xmm0
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
