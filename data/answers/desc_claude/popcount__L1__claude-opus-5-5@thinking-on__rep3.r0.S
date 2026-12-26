    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %ecx, %ecx                  # i = 0
    cmpq    $4, %rdi
    jb      .Ltail

    vmovdqa .LUT(%rip), %ymm4           # nibble popcount table
    vmovdqa .MASK0F(%rip), %ymm5        # 0x0f bytes
    vpxor   %ymm6, %ymm6, %ymm6         # zero for vpsadbw
    movq    %rdi, %r8
    andq    $-4, %r8                    # n rounded down to multiple of 4

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm5, %ymm0, %ymm0         # low nibbles
    vpand   %ymm5, %ymm1, %ymm1         # high nibbles
    vpshufb %ymm0, %ymm4, %ymm0
    vpshufb %ymm1, %ymm4, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0         # per-byte popcounts
    vpsadbw %ymm6, %ymm0, %ymm0         # sum bytes per qword
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec
    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
.Lscalar:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax                   # 2-bit sums
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax                   # 4-bit sums
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax                  # 8-bit sums
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar
.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .balign 32
.LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.MASK0F:
    .fill 32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
