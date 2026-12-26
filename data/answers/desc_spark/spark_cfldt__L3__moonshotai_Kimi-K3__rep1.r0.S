/* spark_cfldt: largest stable timestep
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Each cell has 7 doubles: rho, u, v, w, p, gamma, e  (stride 56 bytes).
 * rate_i = (|u_i| + sqrt(gamma_i * p_i / rho_i)) / dx
 * return cfl / max(rate_i), or DBL_MAX if max rate == 0.
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    xorpd   %xmm2, %xmm2                  # running max of |u| + c_s
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7                   # absolute-value mask

    .p2align 4
.Lloop:
    movsd   0(%rsi), %xmm3                # rho
    movsd   8(%rsi), %xmm4                # u
    movsd   32(%rsi), %xmm5               # p
    movsd   40(%rsi), %xmm6               # gamma
    mulsd   %xmm5, %xmm6                  # gamma * p
    divsd   %xmm3, %xmm6                  # gamma * p / rho
    sqrtsd  %xmm6, %xmm6                  # sound speed
    andpd   %xmm7, %xmm4                  # |u|
    addsd   %xmm6, %xmm4                  # |u| + c_s
    maxsd   %xmm4, %xmm2                  # max = max(max, |u| + c_s)
    addq    $56, %rsi                     # advance one cell (7 doubles)
    decq    %rdi
    jne     .Lloop

    divsd   %xmm0, %xmm2                  # largest rate = max / dx
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2                  # largest rate == 0 ?
    je      .Ldbl_max
    movapd  %xmm1, %xmm0                  # cfl
    divsd   %xmm2, %xmm0                  # cfl / largest rate
    ret

.Ldbl_max:
    movabsq $0x7fefffffffffffff, %rax     # DBL_MAX bit pattern
    movq    %rax, %xmm0
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
