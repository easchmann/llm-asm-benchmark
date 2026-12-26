.intel_syntax noprefix
.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    test rdi, rdi
    jle .Lempty

    movsd xmm2, xmm0          # dx
    movsd xmm3, xmm1          # cfl
    movsd xmm4, QWORD PTR .Lone[rip]
    divsd xmm4, xmm2          # inv = 1.0/dx
    pxor xmm5, xmm5           # maxrate = 0.0
    xorps xmm9, xmm9          # zero for abs mask use

    movq xmm8, QWORD PTR .Labsmask[rip]  # abs mask

    xor rax, rax              # i = 0
    lea rcx, [rsi]            # c pointer base

.Lloop:
    # c = q + 7*i*8 bytes = q + 56*i
    mov rdx, rax
    imul rdx, rdx, 56
    lea rdx, [rsi + rdx]

    movsd xmm6, QWORD PTR [rdx + 8]   # VELX
    andpd xmm6, xmm8                   # u = fabs(velx)

    movsd xmm0, QWORD PTR [rdx + 40]  # GAMC
    mulsd xmm0, QWORD PTR [rdx + 32]  # GAMC*PRES
    divsd xmm0, QWORD PTR [rdx]       # /DENS
    sqrtsd xmm0, xmm0
    addsd xmm0, xmm6                   # u + sqrt(...)
    mulsd xmm0, xmm4                   # rate = (...) * inv

    # if (rate*cfl > maxrate*cfl) maxrate = rate
    movsd xmm1, xmm0
    mulsd xmm1, xmm3           # rate*cfl
    movsd xmm2, xmm5
    mulsd xmm2, xmm3           # maxrate*cfl
    comisd xmm1, xmm2
    jbe .Lskip
    movsd xmm5, xmm0
.Lskip:
    inc rax
    cmp rax, rdi
    jl .Lloop

    # check maxrate != 0.0
    pxor xmm7, xmm7
    ucomisd xmm5, xmm7
    jne .Lnonzero
    jp .Lnonzero
    # maxrate == 0.0, return DBL_MAX
    movsd xmm0, QWORD PTR .Ldblmax[rip]
    ret

.Lnonzero:
    movsd xmm0, QWORD PTR .Lone[rip]
    divsd xmm0, xmm5
    mulsd xmm0, xmm3
    ret

.Lempty:
    # n <= 0, not expected per spec (n>=1) but handle: maxrate stays 0 -> DBL_MAX
    movsd xmm0, QWORD PTR .Ldblmax[rip]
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
