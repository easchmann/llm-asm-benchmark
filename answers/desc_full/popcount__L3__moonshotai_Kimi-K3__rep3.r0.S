    .text
    .globl  popcount
    .type   popcount, @function
/* void popcount(long n, const unsigned long *a, long *counts)
   rdi = n, rsi = a, rdx = counts */
popcount:
    cmpq    $4, %rdi
    jb      .Ltail_start

    vmovdqa .Lmask(%rip), %ymm4       /* 0x0f in every byte */
    vmovdqa .Llut(%rip),  %ymm5       /* popcount of each nibble value */
    vpxor   %ymm7, %ymm7, %ymm7       /* zero */

    .p2align 4,,15
.Lvec_loop:
    vmovdqu (%rsi), %ymm0
    vpand   %ymm4, %ymm0, %ymm2       /* low nibbles */
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1       /* high nibbles */
    vpshufb %ymm2, %ymm5, %ymm2       /* popcount of low nibbles */
    vpshufb %ymm1, %ymm5, %ymm1       /* popcount of high nibbles */
    vpaddb  %ymm1, %ymm2, %ymm2       /* per-byte popcounts */
    vpsadbw %ymm7, %ymm2, %ymm2       /* sum bytes within each qword lane */
    vmovdqu %ymm2, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvec_loop

.Ltail_start:
    testq   %rdi, %rdi
    je      .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Ltail_loop:
    movq    (%rsi), %rax

    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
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
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .fill 32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
