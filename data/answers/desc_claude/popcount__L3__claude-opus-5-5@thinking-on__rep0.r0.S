    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    cmpq    $4, %rdi
    jl      .Lscalar

    vmovdqu .Llut(%rip), %ymm6          # nibble popcount table
    vmovdqu .Lmask(%rip), %ymm7         # 0x0f bytes
    vpxor   %ymm5, %ymm5, %ymm5         # zero

.Lvec8:
    cmpq    $8, %rdi
    jl      .Lvec4
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm8
    vpsrlw  $4, %ymm0, %ymm1
    vpsrlw  $4, %ymm8, %ymm9
    vpand   %ymm7, %ymm0, %ymm0
    vpand   %ymm7, %ymm8, %ymm8
    vpand   %ymm7, %ymm1, %ymm1
    vpand   %ymm7, %ymm9, %ymm9
    vpshufb %ymm0, %ymm6, %ymm2
    vpshufb %ymm8, %ymm6, %ymm10
    vpshufb %ymm1, %ymm6, %ymm3
    vpshufb %ymm9, %ymm6, %ymm11
    vpaddb  %ymm3, %ymm2, %ymm2
    vpaddb  %ymm11, %ymm10, %ymm10
    vpsadbw %ymm5, %ymm2, %ymm2
    vpsadbw %ymm5, %ymm10, %ymm10
    vmovdqu %ymm2, (%rdx)
    vmovdqu %ymm10, 32(%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .Lvec8

.Lvec4:
    cmpq    $4, %rdi
    jl      .Lvecdone
    vmovdqu (%rsi), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm7, %ymm0, %ymm0
    vpand   %ymm7, %ymm1, %ymm1
    vpshufb %ymm0, %ymm6, %ymm2
    vpshufb %ymm1, %ymm6, %ymm3
    vpaddb  %ymm3, %ymm2, %ymm2
    vpsadbw %ymm5, %ymm2, %ymm2
    vmovdqu %ymm2, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

.Lvecdone:
    vzeroupper

.Lscalar:
    testq   %rdi, %rdi
    jle     .Ldone
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
.Lsloop:
    movq    (%rsi), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax
    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lsloop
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
