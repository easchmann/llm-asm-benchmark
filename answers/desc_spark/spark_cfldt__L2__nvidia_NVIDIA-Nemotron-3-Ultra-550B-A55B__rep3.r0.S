.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Load absolute value mask (clear sign bit) into xmm7
    movabs $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    punpcklqdq %xmm7, %xmm7          # duplicate mask to both 64-bit lanes

    # Rstar = 0.0
    xorpd %xmm4, %xmm4

    # Check if n == 0 (though n >= 1 per spec)
    test %rdi, %rdi
    jz .Lreturn_dblmax

.Lloop:
    # Load density (rho) at offset 0
    movsd (%rsi), %xmm2
    # Load x-velocity (u) at offset 8
    movsd 8(%rsi), %xmm3
    # Load pressure (p) at offset 32 (4*8)
    movsd 32(%rsi), %xmm5
    # Load gamma at offset 40 (5*8)
    movsd 40(%rsi), %xmm6

    # a2 = gamma * p / rho
    mulsd %xmm5, %xmm6               # gamma * p
    divsd %xmm2, %xmm6               # / rho -> a2

    # sqrt(a2)
    sqrtsd %xmm6, %xmm6

    # |u|
    andpd %xmm7, %xmm3

    # s = |u| + sqrt(a2)
    addsd %xmm6, %xmm3

    # R = s / dx
    divsd %xmm0, %xmm3

    # Rstar = max(Rstar, R)
    maxsd %xmm3, %xmm4

    # Advance to next cell (7 doubles = 56 bytes)
    addq $56, %rsi
    dec %rdi
    jnz .Lloop

    # After loop: if Rstar == 0 return DBL_MAX
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .Lreturn_dblmax

    # result = cfl / Rstar
    divsd %xmm4, %xmm1
    movsd %xmm1, %xmm0
    ret

.Lreturn_dblmax:
    # Load DBL_MAX (0x7FEFFFFFFFFFFFFF) into xmm0
    movabs $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
