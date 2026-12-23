    .section .rodata
    .align 32
.Lnib_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Llow_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
# Uses only caller-saved registers.
popcount:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    jz      .Ltail

    vmovdqa .Lnib_lut(%rip), %ymm3
    vmovdqa .Llow_mask(%rip), %ymm4
    vpxor   %ymm5, %ymm5, %ymm5

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm0, %ymm0     # low nibbles
    vpand   %ymm4, %ymm1, %ymm1     # high nibbles
    vpshufb %ymm0, %ymm3, %ymm0
    vpshufb %ymm1, %ymm3, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0     # per-byte popcounts
    vpsadbw %ymm5, %ymm0, %ymm0     # sum bytes per 64-bit lane
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax
    # x = x - ((x >> 1) & 0x5555...)
    movabsq $0x5555555555555555, %r9
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax
    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movabsq $0x3333333333333333, %r9
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r9, %rax
    andq    %r9, %r8
    addq    %r8, %rax
    # x = (x + (x >> 4)) & 0x0f0f...
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r10, %rax
    # x = (x * 0x0101...) >> 56
    movabsq $0x0101010101010101, %r11
    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret
    .size popcount, .-popcount
