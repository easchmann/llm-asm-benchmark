    .section .rodata
    .p2align 5
.Llow_nibble_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lnibble_popcount:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .text
    .globl popcount
    .type popcount,@function
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovdqa .Llow_nibble_mask(%rip), %ymm1
    vmovdqa .Lnibble_popcount(%rip), %ymm2
    vpxor   %ymm4, %ymm4, %ymm4

.Lfour_loop:
    cmpq    $4, %rdi
    jb      .Ltail

    vmovdqu (%rsi), %ymm0

    vpand   %ymm1, %ymm0, %ymm3       # low nibbles
    vpsrlw  $4, %ymm0, %ymm5
    vpand   %ymm1, %ymm5, %ymm5       # high nibbles

    vpshufb %ymm3, %ymm2, %ymm3       # popcount(low nibbles)
    vpshufb %ymm5, %ymm2, %ymm5       # popcount(high nibbles)
    vpaddb  %ymm5, %ymm3, %ymm0       # per-byte bit counts
    vpsadbw %ymm4, %ymm0, %ymm0       # one 64-bit count per qword

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lfour_loop

.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lscalar_loop:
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
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount,.-popcount

    .section .note.GNU-stack,"",@progbits
