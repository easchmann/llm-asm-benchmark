.intel_syntax noprefix
.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd xmm2, xmm1
    movsd xmm3, xmm0

    movsd xmm5, qword ptr .Lone[rip]
    divsd xmm5, xmm3

    xorpd xmm6, xmm6
    xor rax, rax
    test rdi, rdi
    jle .Ldone

.Lloop:
    mov rcx, rax
    imul rcx, rcx, 56
    lea rcx, [rsi + rcx]

    movsd xmm0, qword ptr [rcx]
    movsd xmm1, qword ptr [rcx+8]
    movsd xmm7, qword ptr [rcx+32]
    movsd xmm8, qword ptr [rcx+40]

    mulsd xmm8, xmm7
    divsd xmm8, xmm0
    sqrtsd xmm8, xmm8

    movsd xmm9, qword ptr .Labsmask[rip]
    andpd xmm1, xmm9

    addsd xmm1, xmm8
    mulsd xmm1, xmm5

    maxsd xmm6, xmm1

    inc rax
    cmp rax, rdi
    jl .Lloop

.Ldone:
    xorpd xmm0, xmm0
    ucomisd xmm6, xmm0
    jne .Lcompute
    jp .Lcompute
    movsd xmm0, qword ptr .Ldblmax[rip]
    ret

.Lcompute:
    movsd xmm0, xmm2
    divsd xmm0, xmm6
    ret

.section .rodata
.align 8
.Lone:
    .quad 0x3ff0000000000000
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
