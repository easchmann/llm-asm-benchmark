    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    xorl    %ecx, %ecx                  # i = 0
    cmpq    $4, %rdi
    jl      .Ltail_setup

    vmovdqu .Llut(%rip), %ymm7          # nibble popcount LUT
    vmovdqu .Lmask0f(%rip), %ymm6       # 0x0f bytes
    vpxor   %ymm5, %ymm5, %ymm5         # zero

    movq    %rdi, %r8
    andq    $-4, %r8                    # vector-able count
.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm6, %ymm0, %ymm0         # low nibbles
    vpand   %ymm6, %ymm1, %ymm1         # high nibbles
    vpshufb %ymm0, %ymm7, %ymm0
    vpshufb %ymm1, %ymm7, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0         # sum bytes per 64-bit lane
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvloop
    vzeroupper

.Ltail_setup:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
.Ltail:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax
    imulq   .Lones(%rip), %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail
.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask0f:
    .fill 32, 1, 0x0f
    .align 8
.Lones:
    .quad 0x0101010101010101

    .section .note.GNU-stack,"",@progbits
