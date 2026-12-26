    .section .rodata
    .align 32
.Lnibble_tbl:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Llow_mask:
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %ecx, %ecx                  # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax                   # n rounded down to multiple of 4
    jz      .Ltail

    vmovdqa .Lnibble_tbl(%rip), %ymm5
    vmovdqa .Llow_mask(%rip), %ymm6
    vpxor   %ymm7, %ymm7, %ymm7

.Lvec_loop:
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
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax
    # x = x - ((x >> 1) & 0x5555...)
    movq    %rax, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r8
    andq    %r8, %r9
    subq    %r9, %rax
    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movabsq $0x3333333333333333, %r8
    movq    %rax, %r9
    shrq    $2, %r9
    andq    %r8, %r9
    andq    %r8, %rax
    addq    %r9, %rax
    # x = (x + (x >> 4)) & 0x0f0f...
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r8
    andq    %r8, %rax
    # x = (x * 0x0101...) >> 56
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
