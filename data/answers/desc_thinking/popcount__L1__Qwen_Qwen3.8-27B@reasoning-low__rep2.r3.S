    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %r12
    pushq   %r13

    # System V: rdi=n, rsi=a, rdx=counts
    movq    %rdi, %r12            # save n

    # Main loop: 4 elements per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx
    jz      .Ltail_start

    vmovdqa .Lpc_table(%rip),     %ymm0
    vmovdqa .Lnibble_mask(%rip),  %ymm1
    vmovdqa .Lshift4(%rip),       %ymm6
    vmovdqa .Lones_byte(%rip),    %ymm7
    vmovdqa .Lones_word(%rip),    %ymm8
    vmovdqa .Lmask_low(%rip),     %ymm9
    vmovdqa .Lmask_high(%rip),    %ymm10

.Lmain:
    vmovdqu 0(%rsi), %ymm2

    # Low nibble popcounts per byte
    vpand    %ymm2, %ymm1, %ymm3
    vpshufb  %ymm3, %ymm0, %ymm3

    # High nibble popcounts per byte
    vpsrlvq  %ymm6, %ymm2, %ymm4    # shift data right by 4 (shifts, data, dest)
    vpand    %ymm4, %ymm1, %ymm4
    vpshufb  %ymm4, %ymm0, %ymm4

    # Sum: popcount per byte (0-8)
    vpaddb   %ymm3, %ymm4, %ymm5

    # Reduce 32 bytes -> 16 words
    vpmaddubsw %ymm5, %ymm7, %ymm5

    # Reduce 16 words -> 8 dwords
    vpmaddwd   %ymm5, %ymm8, %ymm5

    # Reduce 8 dwords -> 4 qwords (sum adjacent pairs)
    vpand    %ymm5, %ymm9,  %ymm11
    vpand    %ymm5, %ymm10, %ymm12
    vpsrlq   $32, %ymm12, %ymm12
    vpaddq   %ymm11, %ymm12, %ymm5

    vmovdqu  %ymm5, 0(%rdx)

    addq   $32, %rsi
    addq   $32, %rdx
    decq   %rcx
    jnz    .Lmain

.Ltail_start:
    movq   %r12, %rcx
    andq   $3, %rcx
    jz     .Ldone

    # Load scalar constants
    movabs $0x5555555555555555, %r10
    movabs $0x3333333333333333, %r11
    movabs $0x0F0F0F0F0F0F0F0F, %r13

.Ltail:
    movq   (%rsi), %rax

    # Scalar popcount (classic bit manipulation)
    movq   %rax, %r8
    andq   %r10, %r8
    movq   %rax, %r9
    shrq   $1, %r9
    andq   %r10, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    andq   %r11, %r8
    shrq   $2, %r9
    andq   %r11, %r9
    addq   %r9, %r8

    movq   %r8, %r9
    shrq   $4, %r9
    addq   %r9, %r8
    andq   %r13, %r8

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
    popq   %r13
    popq   %r12
    ret

    .p2align 5
.Lpc_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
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

.Lmask_low:
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF

.Lmask_high:
    .quad 0xFFFFFFFF00000000, 0xFFFFFFFF00000000
    .quad 0xFFFFFFFF00000000, 0xFFFFFFFF00000000

    .size popcount, .-popcount
