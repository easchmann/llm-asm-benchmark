    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
    xorq    %rcx, %rcx                  # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                    # n rounded down to multiple of 4
    jz      .Lscalar

    vmovdqu .Llut(%rip), %ymm7          # nibble popcount table
    vmovdqu .Lmask(%rip), %ymm6         # 0x0f bytes
    vpxor   %ymm5, %ymm5, %ymm5         # zero

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpand   %ymm6, %ymm0, %ymm1         # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm6, %ymm2, %ymm2         # high nibbles
    vpshufb %ymm1, %ymm7, %ymm1
    vpshufb %ymm2, %ymm7, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1         # per-byte counts
    vpsadbw %ymm5, %ymm1, %ymm1         # sum bytes per qword
    vmovdqu %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec
    vzeroupper

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lsloop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rax                   # 2-bit sums
    movabsq $0x3333333333333333, %r9
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r9, %rax
    andq    %r9, %r8
    addq    %r8, %rax                   # 4-bit sums
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %rax                   # 8-bit sums
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %rax
    shrq    $56, %rax                   # total in top byte
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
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
