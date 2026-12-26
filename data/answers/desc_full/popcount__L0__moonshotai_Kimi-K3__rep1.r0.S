    .section .rodata
    .p2align 5
.LCmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.LCpop4:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    xorl %r11d, %r11d
    testq %rdi, %rdi
    jle .Lret

    movq %rdi, %r8
    cmpq $4, %r8
    jl .Ltail_test

    movl $1, %r11d
    vpxor %ymm6, %ymm6, %ymm6
    vmovdqa .LCmask0f(%rip), %ymm4
    vmovdqa .LCpop4(%rip), %ymm5

    .p2align 4
.Lvec_loop:
    cmpq $4, %r8
    jl .Ltail_test

    vmovdqu (%rsi), %ymm0
    vpand %ymm4, %ymm0, %ymm1
    vpsrlw $4, %ymm0, %ymm2
    vpand %ymm4, %ymm2, %ymm2

    vpshufb %ymm1, %ymm5, %ymm3
    vpshufb %ymm2, %ymm5, %ymm0
    vpaddb %ymm0, %ymm3, %ymm3
    vpsadbw %ymm6, %ymm3, %ymm3

    vmovdqu %ymm3, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r8
    jmp .Lvec_loop

.Ltail_test:
    testq %r8, %r8
    je .Lret

.Ltail_loop:
    movq (%rsi), %rax
    xorl %r9d, %r9d

.Lpop_scalar:
    testq %rax, %rax
    je .Lstore_scalar
    leaq -1(%rax), %r10
    andq %r10, %rax
    addq $1, %r9
    jmp .Lpop_scalar

.Lstore_scalar:
    movq %r9, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %r8
    jmp .Ltail_test

.Lret:
    testl %r11d, %r11d
    je .Lret_noavx
    vzeroupper
.Lret_noavx:
    ret
    .size popcount, .-popcount
