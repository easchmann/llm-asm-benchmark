    .section .rodata
    .p2align 5
.Lpopcount_mask:
    .fill 32, 1, 0x0f
.Lpopcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .text
    .globl popcount
    .type popcount, @function
popcount:
    movq %rdi, %r8
    cmpq $4, %r8
    jb .Ltail_test

    vmovdqa .Lpopcount_lut(%rip), %ymm0
    vmovdqa .Lpopcount_mask(%rip), %ymm1
    vpxor %ymm2, %ymm2, %ymm2

.Lvector_loop:
    vmovdqu (%rsi), %ymm3

    vpand %ymm1, %ymm3, %ymm4
    vpsrlw $4, %ymm3, %ymm5
    vpand %ymm1, %ymm5, %ymm5

    vpshufb %ymm4, %ymm0, %ymm4
    vpshufb %ymm5, %ymm0, %ymm5
    vpaddb %ymm5, %ymm4, %ymm4

    vpsadbw %ymm2, %ymm4, %ymm4
    vmovdqu %ymm4, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %r8
    cmpq $4, %r8
    jae .Lvector_loop

    vzeroupper

.Ltail_test:
    testq %r8, %r8
    jz .Ldone

.Ltail_loop:
    movq (%rsi), %rax
    xorl %ecx, %ecx

.Lclear_loop:
    testq %rax, %rax
    jz .Ltail_store
    leaq -1(%rax), %r9
    andq %r9, %rax
    incq %rcx
    jmp .Lclear_loop

.Ltail_store:
    movq %rcx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Ltail_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
