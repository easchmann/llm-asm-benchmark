    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of 4-element blocks
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm5      # nibble popcount table
    vmovdqa .Lmask(%rip), %ymm6     # 0x0f bytes
    vpxor   %ymm7, %ymm7, %ymm7     # zero

.Lvloop:
    vmovdqu (%rsi), %ymm0
    vpand   %ymm6, %ymm0, %ymm1     # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm6, %ymm2, %ymm2     # high nibbles
    vpshufb %ymm1, %ymm5, %ymm1
    vpshufb %ymm2, %ymm5, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1     # per-byte popcount
    vpsadbw %ymm7, %ymm1, %ymm1     # sum bytes per qword
    vmovdqu %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvloop

    vzeroupper

.Ltail:
    andq    $3, %rdi
    jz      .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lsloop:
    movq    (%rsi), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax              # 2-bit sums
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax              # 4-bit sums
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax              # 8-bit sums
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
    .balign 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .fill 32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
