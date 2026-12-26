    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
# Scratch registers used: rax, rcx, r8, r9, r10, r11, ymm0-ymm5
popcount:
    xorl    %eax, %eax                  # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx                   # number of elements done with AVX2
    jz      .Ltail

    vbroadcasti128 .Llut(%rip), %ymm3   # nibble popcount LUT in both lanes
    vpbroadcastb .Lmask(%rip), %ymm4    # 0x0f in every byte
    vpxor   %ymm5, %ymm5, %ymm5         # zero for vpsadbw

    .p2align 4
.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm4, %ymm0, %ymm1         # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2         # high nibbles
    vpshufb %ymm1, %ymm3, %ymm1         # popcount of low nibbles
    vpshufb %ymm2, %ymm3, %ymm2         # popcount of high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1         # per-byte popcount
    vpsadbw %ymm5, %ymm1, %ymm1         # sum 8 bytes -> 64-bit count
    vmovdqu %ymm1, (%rdx,%rax,8)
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
    .p2align 4
.Lsloop:
    movq    (%rsi,%rax,8), %rcx         # x
    movq    %rcx, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rcx                  # x -= (x >> 1) & 0x55..
    movq    %rcx, %r11
    shrq    $2, %r11
    andq    %r9, %rcx
    andq    %r9, %r11
    addq    %r11, %rcx                  # 2-bit sums -> 4-bit sums
    movq    %rcx, %r11
    shrq    $4, %r11
    addq    %r11, %rcx
    andq    %r10, %rcx                  # per-byte sums
    movabsq $0x0101010101010101, %r11
    imulq   %r11, %rcx                  # total in top byte
    shrq    $56, %rcx
    movq    %rcx, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsloop
.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 4
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .byte 0x0f

    .section .note.GNU-stack,"",@progbits
