    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx               # number of elements for vector loop
    jz      .Ltail

    vmovdqu .Llut(%rip), %ymm5      # nibble popcount lookup table
    vmovdqu .Lmask(%rip), %ymm4     # 0x0f bytes
    vpxor   %ymm3, %ymm3, %ymm3     # zero for vpsadbw

.Lvloop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm4, %ymm0, %ymm1     # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2     # high nibbles
    vpshufb %ymm1, %ymm5, %ymm1
    vpshufb %ymm2, %ymm5, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1     # per-byte popcounts
    vpsadbw %ymm3, %ymm1, %ymm1     # sum bytes within each 64-bit lane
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

.Lsloop:
    movq    (%rsi,%rax,8), %rcx     # v
    movq    %rcx, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rcx              # x = v - ((v>>1) & 0x55..)
    movq    %rcx, %r11
    andq    %r9, %rcx
    shrq    $2, %r11
    andq    %r9, %r11
    addq    %r11, %rcx              # x = (x & 0x33..) + ((x>>2) & 0x33..)
    movq    %rcx, %r11
    shrq    $4, %r11
    addq    %r11, %rcx
    andq    %r10, %rcx              # x = (x + (x>>4)) & 0x0f..
    movq    %rcx, %r11
    shrq    $8, %r11
    addq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $16, %r11
    addq    %r11, %rcx
    movq    %rcx, %r11
    shrq    $32, %r11
    addq    %r11, %rcx
    andl    $0x7f, %ecx             # total in low byte (max 64)
    movq    %rcx, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsloop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .fill 32,1,0x0f

    .section .note.GNU-stack,"",@progbits
