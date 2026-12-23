.intel_syntax noprefix
.globl spark_cfldt
.text
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd xmm3, xmm1          # cfl saved

    mov rax, 1
    cvtsi2sd xmm14, rax       # 1.0
    divsd xmm14, xmm0         # lambda = 1.0/dx
    movsd xmm15, xmm14        # xmm15 = lambda

    xorpd xmm13, xmm13        # Rstar = 0.0

    mov rax, 0x7fffffffffffffff
    movq xmm12, rax          # abs mask in low 64 bits

    xor rcx, rcx              # i = 0
    test rdi, rdi
    jle .Ldone

.Lloop:
    # cell base pointer = rsi + 56*i
    mov rdx, rcx
    imul rdx, rdx, 56
    lea rdx, [rsi + rdx]

    movsd xmm2, [rdx]          # rho
    movsd xmm4, [rdx+8]        # u
    movsd xmm5, [rdx+32]       # p
    movsd xmm6, [rdx+40]       # gamma

    # a2 = gamma * p / rho
    mulsd xmm6, xmm5
    divsd xmm6, xmm2

    # sqrt(a2)
    sqrtsd xmm6, xmm6

    # |u|
    movsd xmm7, xmm4
    andpd xmm7, xmm12

    addsd xmm7, xmm6          # s = |u| + sqrt(a2)

    mulsd xmm7, xmm15         # R = s * lambda

    # if R > Rstar, Rstar = R
    maxsd xmm13, xmm7

    inc rcx
    cmp rcx, rdi
    jl .Lloop

.Ldone:
    # if Rstar == 0, result is DBL_MAX; else cfl/Rstar
    xorpd xmm0, xmm0
    ucomisd xmm13, xmm0
    jne .Lcompute
    jp .Lcompute
    # Rstar == 0 case
    mov rax, 0x7fefffffffffffff
    movq xmm0, rax
    ret

.Lcompute:
    movsd xmm0, xmm3
    divsd xmm0, xmm13
    ret

.size spark_cfldt, .-spark_cfldt
