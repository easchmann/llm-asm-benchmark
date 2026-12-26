    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi=n, rsi=a, rdx=counts

    movq   %rdi, %r12            # save n

    # Main loop: 4 elements per iteration
    movq   %rdi, %rcx
    shrq   $2, %rcx
    jz     .Ltail_start

    vmovdqa .Lpc_table(%rip),    %ymm0
    vmovdqa .Lnibble_mask(%rip), %ymm1
    vmovdqa .Lshift4(%rip),      %ymm6
    vmovdqa .Lones_byte(%rip),   %ymm7
    vmovdqa .Lones_word(%rip),   %ymm8
    vmovdqa .Lones_dword(%rip),  %ymm9

.Lmain:
    vmovdqu 0(%rsi), %ymm2

    # Low nibble popcounts per byte
    vpand    %ymm2, %ymm1, %ymm3
    vpshufb  %ymm3, %ymm0, %ymm3

    # High nibble popcounts per byte
    vpsrlvq  %ymm2, %ymm6, %ymm4
    vpand    %ymm4, %ymm1, %ymm4
    vpshufb  %ymm4, %ymm0, %ymm4

    # Sum: popcount per byte (0-8)
    vpaddb   %ymm3, %ymm4, %ymm5

    # Reduce 8 bytes -> 1 qword per 64-bit element
    vpmaddubsw %ymm5, %ymm7, %ymm5   # 32B -> 16W
    vpmaddwd   %ymm5, %ymm8, %ymm5   # 16W -> 8D
    vpmadddd   %ymm5, %ymm9, %ymm5   # 8D -> 4Q

    vmovdqu  %ymm5, 0(%rdx)

    addq   $32, %rsi
    addq   $32, %rdx
    decq   %rcx
    jnz    .Lmain

.Ltail_start:
    movq   %r12, %rcx
    andq   $3, %rcx
    jz     .Ldone

.Ltail:
    movq   (%rsi), %rax

    # Scalar popcount (classic bit manipulation)
    movq   %rax, %r8
    andq   $0x5555555555555555, %r8
    movq   %rax, %r9
    shrq   $1, %r9
    andq   $0x5555555555555555, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    andq   $0x3333333333333333, %r8
    shrq   $2, %r9
    andq   $0x3333333333333333, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    shrq   $4, %r9
    addq   %r9, %r8
    andq   $0x0F0F0F0F0F0F0F0F, %r8

    movq   %r8, %r9
    shrq   $8, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    shrq   $16, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    shrq   $32, %r9
    addq   %r9, %r8

    andq   $0x3F, %r8

    movq   %r8, (%rdx)

    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rcx
    jnz    .Ltail

.Ldone:
    vzeroupper
    ret

    .p2align 5
.Lpc_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.Lnibble_mask:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

.Lshift4:
    .quad 4, 4, 4, 4

.Lones_byte:
    .byte 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1

.Lones_word:
    .short 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .short 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .short 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .short 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1

.Lones_dword:
    .long 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    .long 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1

    .size popcount, .-popcount
