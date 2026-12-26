    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# W_k into register \dst, for component k (k = 1..4)
# xmm8 = rho0, xmm9 = rho, xmm0 = -(dt/dx), xmm2 = c1, xmm3 = c2, xmm4 = c3
    .macro WCOMP k, dst
    movsd   8*\k(%rsi), \dst
    mulsd   %xmm8, \dst             # rho0*v0
    mulsd   %xmm2, \dst             # c1*U0
    movsd   8*\k(%rdx), %xmm10
    mulsd   %xmm9, %xmm10           # rho*v
    mulsd   %xmm3, %xmm10           # c2*Us
    addsd   %xmm10, \dst
    movsd   40+8*\k(%rcx), %xmm10
    subsd   8*\k(%rcx), %xmm10      # flux[i+1][k]-flux[i][k]
    mulsd   %xmm0, %xmm10           # -(dt/dx)*df
    mulsd   %xmm4, %xmm10           # c3*(...)
    addsd   %xmm10, \dst
    .endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    divsd   %xmm1, %xmm0            # dt/dx
    movabsq $0x8000000000000000, %rax
    movq    %rax, %xmm1
    xorpd   %xmm1, %xmm0            # -(dt/dx)
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm7             # 0.5

.Lloop:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rho

    # W0
    movsd   %xmm8, %xmm1
    mulsd   %xmm2, %xmm1            # c1*rho0
    movsd   %xmm9, %xmm10
    mulsd   %xmm3, %xmm10           # c2*rho
    addsd   %xmm10, %xmm1
    movsd   40(%rcx), %xmm10
    subsd   (%rcx), %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm1

    WCOMP   1, %xmm12
    WCOMP   2, %xmm13
    WCOMP   3, %xmm14
    WCOMP   4, %xmm15

    maxsd   %xmm5, %xmm1            # rho' = max(W0, smalldens)
    divsd   %xmm1, %xmm12           # vx'
    divsd   %xmm1, %xmm13           # vy'
    divsd   %xmm1, %xmm14           # vz'
    divsd   %xmm1, %xmm15           # W4/rho'
    maxsd   %xmm6, %xmm15           # E'

    movsd   %xmm12, %xmm8
    mulsd   %xmm12, %xmm8           # vx^2
    movsd   %xmm13, %xmm9
    mulsd   %xmm13, %xmm9           # vy^2
    addsd   %xmm9, %xmm8
    movsd   %xmm14, %xmm9
    mulsd   %xmm14, %xmm9           # vz^2
    addsd   %xmm9, %xmm8
    mulsd   %xmm7, %xmm8            # 0.5*(...)
    movsd   %xmm15, %xmm11
    subsd   %xmm8, %xmm11
    maxsd   %xmm6, %xmm11           # e'

    movsd   %xmm1,  (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm11, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
