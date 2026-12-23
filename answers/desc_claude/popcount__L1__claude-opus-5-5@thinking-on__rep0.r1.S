    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %eax, %eax                  # i = 0
    movq    %rdi, %r9
    andq    $-4, %r9                    # vectorizable count
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm6
    vmovdqa .Lmask(%rip), %ymm7
    vpxor   %ymm5, %ymm5, %ymm5

.Lvec:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm7, %ymm0, %ymm1         # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm7, %ymm2, %ymm2         # high nibbles
    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1         # sum bytes per 64-bit lane
    vmovdqu %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lvec

    vzeroupper

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    movabsq $0x5555555555555555, %rcx
    movabsq $0x3333333333333333, %r10
    movabsq $0x0F0F0F0F0F0F0F0F, %r11

.Lscalar:
    movq    (%rsi,%rax,8), %r9          # x
    movq    %r9, %r8
    shrq    $1, %r8
    andq    %rcx, %r8
    subq    %r8, %r9                    # x - ((x>>1)&0x55..)
    movq    %r9, %r8
    shrq    $2, %r8
    andq    %r10, %r9
    andq    %r10, %r8
    addq    %r8, %r9                    # (x&0x33..)+((x>>2)&0x33..)
    movq    %r9, %r8
    shrq    $4, %r8
    addq    %r8, %r9
    andq    %r11, %r9                   # (x + (x>>4)) & 0x0f..
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %r9
    shrq    $56, %r9
    movq    %r9, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask:
    .rept 32
    .byte 0x0f
    .endr

    .section .note.GNU-stack,"",@progbits
