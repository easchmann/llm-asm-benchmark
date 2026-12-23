    .section .rodata
    .balign 32
.Lpc_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lpc_mask:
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
    vmovdqa .Lpc_lut(%rip), %ymm4
    vmovdqa .Lpc_mask(%rip), %ymm3
    vpxor   %ymm5, %ymm5, %ymm5

    cmpq    $4, %rdi
    jl      .Ltail

.Lloop4:
    vmovdqu (%rsi), %ymm0
    vpand   %ymm3, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm3, %ymm0, %ymm0
    vpshufb %ymm1, %ymm4, %ymm1
    vpshufb %ymm0, %ymm4, %ymm0
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop4

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

.Lloop1:
    vmovq   (%rsi), %xmm0
    vpand   %xmm3, %xmm0, %xmm1
    vpsrlw  $4, %xmm0, %xmm0
    vpand   %xmm3, %xmm0, %xmm0
    vpshufb %xmm1, %xmm4, %xmm1
    vpshufb %xmm0, %xmm4, %xmm0
    vpaddb  %xmm1, %xmm0, %xmm0
    vpsadbw %xmm5, %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
