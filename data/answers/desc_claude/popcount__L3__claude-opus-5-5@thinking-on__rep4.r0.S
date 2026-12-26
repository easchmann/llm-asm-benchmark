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
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %eax, %eax                  # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx                   # number of elements handled by vector loop
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm6
    vmovdqa .Lmask(%rip), %ymm7
    vpxor   %ymm5, %ymm5, %ymm5

.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm7, %ymm0, %ymm1         # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm7, %ymm2, %ymm2         # high nibbles
    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm0         # per-byte counts
    vpsadbw %ymm5, %ymm0, %ymm0         # sum bytes within each 64-bit lane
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
    movabsq $0x0101010101010101, %r11

.Lsloop:
    movq    (%rsi,%rax,8), %rcx
    movq    %rcx, %r12
    shrq    $1, %r12
    andq    %r8, %r12
    subq    %r12, %rcx                  # x - ((x>>1)&0x55..)
    movq    %rcx, %r12
    andq    %r9, %rcx
    shrq    $2, %r12
    andq    %r9, %r12
    addq    %r12, %rcx                  # (x&0x33..) + ((x>>2)&0x33..)
    movq    %rcx, %r12
    shrq    $4, %r12
    addq    %r12, %rcx
    andq    %r10, %rcx                  # (x + (x>>4)) & 0x0f..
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
