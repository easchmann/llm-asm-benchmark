.text
.globl spark_cfldt
.type spark_cfldt,@function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

spark_cfldt:
    testq %rdi, %rdi
    jle .Lempty

    movsd %xmm0, %xmm2          # dx
    movsd %xmm1, %xmm3          # cfl
    movsd .Lone(%rip), %xmm4
    divsd %xmm2, %xmm4          # inv = 1.0/dx
    pxor %xmm5, %xmm5           # maxrate = 0.0

    movq .Labsmask(%rip), %xmm8  # abs mask

    xorq %rax, %rax              # i = 0

.Lloop:
    movq %rax, %rdx
    imulq $56, %rdx
    leaq (%rsi, %rdx), %rdx

    movsd 8(%rdx), %xmm6     # VELX
    andpd %xmm8, %xmm6       # u = fabs(velx)

    movsd 40(%rdx), %xmm0    # GAMC
    mulsd 32(%rdx), %xmm0    # GAMC*PRES
    divsd (%rdx), %xmm0      # /DENS
    sqrtsd %xmm0, %xmm0
    addsd %xmm6, %xmm0       # u + sqrt(...)
    mulsd %xmm4, %xmm0       # rate = (...) * inv

    # if (rate*cfl > maxrate*cfl) maxrate = rate
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1       # rate*cfl
    movsd %xmm5, %xmm2
    mulsd %xmm3, %xmm2       # maxrate*cfl
    comisd %xmm2, %xmm1
    jbe .Lskip
    movsd %xmm0, %xmm5
.Lskip:
    incq %rax
    cmpq %rdi, %rax
    jl .Lloop

    # check maxrate != 0.0
    pxor %xmm7, %xmm7
    ucomisd %xmm7, %xmm5
    jne .Lnonzero
    jp .Lnonzero
    movsd .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd .Lone(%rip), %xmm0
    divsd %xmm5, %xmm0
    mulsd %xmm3, %xmm0
    ret

.Lempty:
    movsd .Ldblmax(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x0

.align 8
.Lone:
    .quad 0x3ff0000000000000   # 1.0

.Ldblmax:
    .quad 0x7fefffffffffffff   # DBL_MAX
