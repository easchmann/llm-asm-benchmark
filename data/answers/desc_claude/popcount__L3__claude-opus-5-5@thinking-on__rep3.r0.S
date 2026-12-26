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
    andq    $-4, %rcx                   # vector limit
    jz      .Ltail_setup

    vmovdqa .Llut(%rip), %ymm4
    vmovdqa .Lmask(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6

.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm5, %ymm0, %ymm0         # low nibbles
    vpand   %ymm5, %ymm1, %ymm1         # high nibbles
    vpshufb %ymm0, %ymm4, %ymm0
    vpshufb %ymm1, %ymm4, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsadbw %ymm6, %ymm0, %ymm0         # sum bytes per 64-bit lane
    vmovdqu %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvloop

    vzeroupper

.Ltail_setup:
    cmpq    %rdi, %rax
    jae     .Ldone
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Ltail:
    movq    (%rsi,%rax,8), %rcx
    movq    %rcx, %r9
    movabsq $0x3333333333333333, %r9
    movq    %rcx, %rdx_save_dummy_unused, %r9  # (placeholder removed below)
