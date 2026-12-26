.intel_syntax noprefix
.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    # Save cfl and dx
    movsd xmm2, xmm1          # xmm2 = cfl
    movsd xmm3, xmm0          # xmm3 = dx

    movsd xmm4, xmm3
    movsd xmm1, 1.0_const    # placeholder, replaced below

    # We'll compute invdx = 1.0 / dx
    movsd xmm5, qword ptr .Lone[rip]
    divsd xmm5, xmm3          # xmm5 = 1/dx

    xorpd xmm6, xmm6          # xmm6 = maxrate = 0
    xor rax, rax              # i = 0
    test rdi, rdi
    jle .Ldone

.Lloop:
    # offset = i*7*8 = i*56
    mov rcx, rax
    imul rcx, rcx, 56
    lea rcx, [rsi + rcx]

    movsd xmm0, qword [rcx]        # rho
    movsd xmm1, qword [rcx+8]      # u
    movsd xmm7, qword [rcx+32]     # p
    movsd xmm8, qword [rcx+40]     # gamma

    # compute gamma*p/rho
    mulsd xmm8, xmm7
    divsd xmm8, xmm0
    sqrtsd xmm8, xmm8

    # |u|
    movsd xmm9, qword ptr .Labsmask[rip]
    andpd xmm1, xmm9

    addsd xmm1, xmm8
    mulsd xmm1, xmm5     # rate = (|u| + sqrt(...)) * invdx

    maxsd xmm6, xmm1

    inc rax
    cmp rax, rdi
    jl .Lloop

.Ldone:
    # if maxrate == 0 -> DBL_MAX, else cfl/maxrate
    xorpd xmm0, xmm0
    ucomisd xmm6, xmm0
    jne .Lcompute
    jp .Lcompute
    # maxrate == 0
    movsd xmm0, qword ptr .Ldblmax[rip]
    ret

.Lcompute:
    movsd xmm0, xmm2
    divsd xmm0, xmm6
    ret

.section .rodata
.align 8
.Lone:
    .quad 0x3ff0000000000000   # 1.0
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Ldblmax:
    .quad 0x7fefffffffffffff   # DBL_MAX
