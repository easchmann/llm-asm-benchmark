    .section .rodata
    .align 32
.Lpopcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xorl    %ecx, %ecx                  # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax                   # rax = n rounded down to multiple of 4
    jz      .Ltail

    vmovdqa .Lpopcnt_lut(%rip), %ymm4
    vmovdqa .Lnibble_mask(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpand   %ymm5, %ymm0, %ymm1         # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2         # high nibbles
    vpshufb %ymm1, %ymm4, %ymm1
    vpshufb %ymm2, %ymm4, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1         # per-byte counts
    vpsadbw %ymm6, %ymm1, %ymm1         # sum bytes into each qword
    vmovdqu %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax                   # 2-bit counts
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax                   # 4-bit counts
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax                  # byte counts
    movq    %rax, %r8
    shlq    $8, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shlq    $16, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shlq    $32, %r8
    addq    %r8, %rax
    shrq    $56, %rax                   # total in top byte
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
