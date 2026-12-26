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
    andq    $-4, %rcx
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm6
    vmovdqa .Lmask(%rip), %ymm7
    vpxor   %ymm5, %ymm5, %ymm5

.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm7, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm7, %ymm2, %ymm2
    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0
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
    movq    (%rsi,%rax,8), %rcx         # x
    movq    %rcx, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rcx                  # x - ((x>>1)&m1)

    movq    %rcx, %r11
    shrq    $2, %r11
    andq    %r9, %r11
    andq    %r9, %rcx
    addq    %r11, %rcx                  # 2-bit -> 4-bit sums

    movq    %rcx, %r11
    shrq    $4, %r11
    addq    %r11, %rcx
    andq    %r10, %rcx                  # per-byte sums

    movq    %rcx, %r11
    shrq    $8, %r11
    addq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $16, %r11
    addq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $32, %r11
    addq    %r11, %rcx
    andq    $127, %rcx

    movq    %rcx, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsloop

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
