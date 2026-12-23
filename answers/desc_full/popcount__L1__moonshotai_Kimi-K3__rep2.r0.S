    .text
    .globl popcount
    .type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of full 4-element blocks
    je      .Ltail_setup

    vpxor   %xmm0, %xmm0, %xmm0     # zero register
    vmovdqa .Lmask0f(%rip), %ymm2   # 0x0f in every byte
    vmovdqa .Llookup(%rip), %ymm3   # popcount(nibble) table, both lanes

    .p2align 4
.Lloop4:
    vmovdqu (%rsi), %ymm1           # a[i..i+3]
    vpsrlw  $4, %ymm1, %ymm5
    vpand   %ymm2, %ymm1, %ymm4     # low nibbles
    vpand   %ymm2, %ymm5, %ymm5     # high nibbles
    vpshufb %ymm4, %ymm3, %ymm4     # popcounts of low nibbles
    vpshufb %ymm5, %ymm3, %ymm5     # popcounts of high nibbles
    vpaddb  %ymm5, %ymm4, %ymm4     # per-byte popcounts (0..8)
    vpsadbw %ymm0, %ymm4, %ymm4     # sum 8 bytes -> per-qword counts
    vmovdqu %ymm4, (%rdx)           # counts[i..i+3]
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop4

    vzeroupper

.Ltail_setup:
    andq    $3, %rdi                # remaining elements (n % 4)
    je      .Ldone
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
.Ltail:
    movq    (%rsi), %rax            # x = a[i]
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax              # x -= (x >> 1) & 0x55...
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax              # (x & 0x33...) + ((x >> 2) & 0x33...)
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax              # (x + (x >> 4)) & 0x0f...
    imulq   %r11, %rax              # horizontal byte sum in top byte
    shrq    $56, %rax
    movq    %rax, (%rdx)            # counts[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail
.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask0f:
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
    .long   0x0f0f0f0f
.Llookup:
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
