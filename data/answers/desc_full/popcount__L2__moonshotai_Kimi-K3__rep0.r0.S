    .text
    .globl  popcount
    .type   popcount, @function

popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* number of 4-element (AVX2) iterations */
    je      .Ltail

    vmovdqa .Lctab(%rip), %ymm2     /* nibble popcount lookup table */
    vmovdqa .Lcmask(%rip), %ymm3    /* 0x0f in every byte */
    vpxor   %ymm4, %ymm4, %ymm4     /* zero for vpsadbw */

    .p2align 4
.Lloop:
    vmovdqu (%rsi), %ymm0           /* 4 elements of a */
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm3, %ymm0, %ymm0     /* low nibbles */
    vpand   %ymm3, %ymm1, %ymm1     /* high nibbles */
    vpshufb %ymm0, %ymm2, %ymm0     /* popcount of low nibbles */
    vpshufb %ymm1, %ymm2, %ymm1     /* popcount of high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0     /* per-byte popcounts (0..8) */
    vpsadbw %ymm4, %ymm0, %ymm0     /* sum 8 bytes -> one qword per element */
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop

.Ltail:
    andl    $3, %edi                /* remaining elements (0..3) */
    je      .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Ltail_loop:
    movq    (%rsi), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax              /* x - ((x >> 1) & 0x5555...) */
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax              /* 2-bit counts */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax              /* per-nibble counts */
    imulq   %r11, %rax              /* sum of bytes in top byte */
    shrq    $56, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lctab:                             /* popcount(i) for i = 0..15, both lanes */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lcmask:
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
