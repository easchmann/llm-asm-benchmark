.intel_syntax noprefix
.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    # maxrate in xmm2, init to 0
    pxor xmm2, xmm2
    movsd xmm3, xmm0       # save dx
    movsd xmm4, xmm1       # save cfl

    xor rax, rax           # i = 0
    test rdi, rdi
    jle .Ldone_loop

.Lloop:
    # offset = rax*7*8 = rax*56
    lea rcx, [rax*8]
    lea rcx, [rcx + rax*8*6]   # rcx = rax*56
    lea rdx, [rsi + rcx]

    movsd xmm0, [rdx + 8]      # u
    movsd xmm1, [rdx]          # rho
    movsd xmm5, [rdx + 32]     # p
    movsd xmm6, [rdx + 40]     # gamma

    mulsd xmm6, xmm5           # gamma*p
    divsd xmm6, xmm1           # gamma*p/rho
    sqrtsd xmm6, xmm6          # sqrt(...)

    # fabs(u)
    movq xmm7, xmm0
    movabs rcx, 0x7FFFFFFFFFFFFFFF
    movq xmm1, rcx
    pand xmm7, xmm1

    addsd xmm7, xmm6           # |u| + sqrt(...)
    divsd xmm7, xmm3           # rate = (...) / dx

    maxsd xmm2, xmm7

    inc rax
    cmp rax, rdi
    jl .Lloop

.Ldone_loop:
    pxor xmm0, xmm0
    ucomisd xmm2, xmm0
    jne .Lnonzero

    # return DBL_MAX
    movabs rax, 0x7FEFFFFFFFFFFFFF
    movq xmm0, rax
    ret

.Lnonzero:
    movsd xmm0, xmm4
    divsd xmm0, xmm2
    ret

.size spark_cfldt, .-spark_cfldt
