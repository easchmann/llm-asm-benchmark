    .section .rodata
    .balign 32
lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
msk:
    .fill 32,1,0x0f

    .text
    .globl popcount
    .type popcount, @function
popcount:
    cmp $4, %rdi
    jl 2f
    vmovdqa lut(%rip), %ymm2
    vmovdqa msk(%rip), %ymm3
    vpxor %ymm4, %ymm4, %ymm4
1:
    vmovdqu (%rsi), %ymm0
    vpsrlw $4, %ymm0, %ymm1
    vpand %ymm3, %ymm0, %ymm0
    vpand %ymm3, %ymm1, %ymm1
    vpshufb %ymm0, %ymm2, %ymm0
    vpshufb %ymm1, %ymm2, %ymm1
    vpaddb %ymm1, %ymm0, %ymm0
    vpsadbw %ymm4, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jge 1b
    vzeroupper
2:
    test %rdi, %rdi
    jle 4f
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11
3:
    mov (%rsi), %rax
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax
    mov %rax, %rcx
    shr $2, %rax
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax
    imul %r11, %rax
    shr $56, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz 3b
4:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
