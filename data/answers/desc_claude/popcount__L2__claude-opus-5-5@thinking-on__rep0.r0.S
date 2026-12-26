    .section .rodata
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

    .text
    .globl popcount
    .type popcount, @function
popcount:
    xorl    %eax, %eax
    movq    %rdi, %rcx
    andq    $-4, %rcx
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm4
    vmovdqa .Lmask(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6

.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpand   %ymm5, %ymm1, %ymm1
    vpshufb %ymm0, %ymm4, %ymm0
    vpshufb %ymm1, %ymm4, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsadbw %ymm6, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvloop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10

.Lsloop:
    movq    (%rsi,%rax,8), %rcx
    movq    %rcx, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $2, %r11
    andq    %r9, %rcx
    andq    %r9, %r11
    addq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $4, %r11
    addq    %r11, %rcx
    andq    %r10, %rcx
    movabsq $0x0101010101010101, %r11
    imulq   %r11, %rcx
    shrq    $56, %rcx
    movq    %rcx, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsloop

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
