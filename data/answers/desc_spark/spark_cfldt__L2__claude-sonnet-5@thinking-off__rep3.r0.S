.intel_syntax noprefix
.globl spark_cfldt
.text
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    # compute lambda = 1/dx, keep cfl in xmm1
    movsd xmm2, xmm0          # dx
    movsd xmm3, xmm1          # cfl saved
    movsd xmm0, xmm1          # cfl (will reuse xmm1 for 1.0)

    # xmm15 = lambda = 1/dx
    movsd xmm15, xmm0         # placeholder, will overwrite below
    mov rax, 1
    cvtsi2sd xmm14, rax       # 1.0
    divsd xmm14, xmm2         # lambda = 1.0/dx
    movsd xmm15, xmm14        # xmm15 = lambda

    movsd xmm1, xmm3          # xmm1 = cfl (restore)

    xorpd xmm13, xmm13        # Rstar = 0.0

    xor rcx, rcx              # i = 0
    mov rax, rdi              # n
    test rax, rax
    jle .Ldone

.Lloop:
    # cell base pointer = rsi + 7*i*8 = rsi + 56*i
    mov rdx, rcx
    imul rdx, rdx, 56
    lea rdx, [rsi + rdx]

    movsd xmm2, [rdx]          # rho
    movsd xmm3, [rdx+8]        # u
    movsd xmm4, [rdx+32]       # p
    movsd xmm5, [rdx+40]       # gamma

    # a2 = gamma * p / rho
    mulsd xmm5, xmm4
    divsd xmm5, xmm2

    # sqrt(a2)
    sqrtsd xmm5, xmm5

    # |u|
    movsd xmm6, xmm3
    andpd xmm6, [.Labsmask]

    addsd xmm6, xmm5          # s = |u| + sqrt(a2)

    mulsd xmm6, xmm15         # R = s * lambda

    # compare: if R > Rstar, Rstar = R
    movsd xmm7, xmm6
    maxsd xmm7, xmm13
    movsd xmm13, xmm7

    inc rcx
    cmp rcx, rdi
    jl .Lloop

.Ldone:
    # if Rstar == 0 -> DBL_MAX, else cfl/Rstar
    xorpd xmm0, xmm0
    ucomisd xmm13, xmm0
    jne .Lcompute
    jp .Lcompute
    # Rstar == 0
    mov rax, 0x7FEFFFFFFFFFFFFF
    movq xmm0, rax
    ret

.Lcompute:
    movsd xmm0, xmm1
    divsd xmm0, xmm13
    ret

.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000

.size spark_cfldt, .-spark_cfldt
