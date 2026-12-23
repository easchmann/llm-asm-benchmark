    .section .rodata
    .align 16
.Lnibble_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 16
.Lmask0f:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %ecx, %ecx                  # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                    # n rounded down to multiple of 4
    jz      .Ltail

    vbroadcasti128 .Lnibble_lut(%rip), %ymm5
    vbroadcasti128 .Lmask0f(%rip), %ymm6
    vpxor   %ymm7, %ymm7, %ymm7

.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm6, %ymm0, %ymm0         # low nibbles
    vpand   %ymm6, %ymm1, %ymm1         # high nibbles
    vpshufb %ymm0, %ymm5, %ymm0
    vpshufb %ymm1, %ymm5, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsadbw %ymm7, %ymm0, %ymm0         # sum bytes per 64-bit lane
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvloop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    movabsq $0x0101010101010101, %r8

.Lsloop:
    movq    (%rsi,%rcx,8), %rax
    # x = x - ((x >> 1) & 0x5555...)
    movq    %rax, %rax
    shrq    $0, %rax
    pushq   %rbx
    movq    %rax, %rbx
    shrq    $1, %rbx
    andq    %r9, %rbx
    subq    %rbx, %rax
    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movq    %rax, %rbx
    shrq    $2, %rbx
    andq    %r10, %rax
    andq    %r10, %rbx
    addq    %rbx, %rax
    # x = (x + (x >> 4)) & 0x0f0f...
    movq    %rax, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rax
    andq    %r11, %rax
    # x = (x * 0x0101...) >> 56
    imulq   %r8, %rax
    shrq    $56, %rax
    popq    %rbx
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lsloop

.Ldone:
    ret
    .size popcount, .-popcount
