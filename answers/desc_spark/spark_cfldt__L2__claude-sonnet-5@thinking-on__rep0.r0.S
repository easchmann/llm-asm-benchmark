.section .text
.globl spark_cfldt
.type spark_cfldt,@function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    xorpd   %xmm2, %xmm2          # Rmax = 0.0
    pcmpeqd %xmm3, %xmm3          # all bits set
    psrlq   $1, %xmm3             # abs mask: 0x7fffffffffffffff in each qword
    mov     %rdi, %rcx            # n
    test    %rcx, %rcx
    jle     .Ldone                # n is guaranteed >= 1, but guard anyway

.Lloop:
    movsd   (%rsi), %xmm4         # rho
    movsd   8(%rsi), %xmm5        # u
    andpd   %xmm3, %xmm5          # |u|
    movsd   32(%rsi), %xmm6       # p
    movsd   40(%rsi), %xmm7       # gamma
    mulsd   %xmm7, %xmm6          # gamma*p
    divsd   %xmm4, %xmm6          # a2 = gamma*p/rho
    sqrtsd  %xmm6, %xmm6          # sqrt(a2)
    addsd   %xmm6, %xmm5          # s = |u| + sqrt(a2)
    divsd   %xmm0, %xmm5          # R_i = s / dx
    maxsd   %xmm5, %xmm2          # Rmax = max(Rmax, R_i)

    add     $56, %rsi             # advance to next cell (7 doubles)
    dec     %rcx
    jnz     .Lloop

.Ldone:
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm2          # compare Rmax to 0.0
    je      .Lzero

    movsd   %xmm1, %xmm0          # result = cfl / Rmax
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   # DBL_MAX bit pattern
    movq    %rax, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
