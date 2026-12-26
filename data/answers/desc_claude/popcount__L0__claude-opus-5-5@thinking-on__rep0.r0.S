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
    # rdi = n, rsi = a, rdx = counts
    xorl    %ecx, %ecx
    movq    %rdi, %rax
    andq    $-4, %rax
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm4
    vmovdqa .Lmask(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6
.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpand   %ymm5, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2
    vpshufb %ymm1, %ymm4, %ymm1
    vpshufb %ymm2, %ymm4, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm6, %ymm1, %ymm1
    vmovdqu %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvloop
    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
.Lsloop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax
    movq    %rax, %r8
    shrq    $8, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $16, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $32, %r8
    addq    %r8, %rax
    andl    $0x7f, %eax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lsloop
.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
