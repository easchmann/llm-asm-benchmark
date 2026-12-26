    .section .rodata
    .p2align 5
.Lpc_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lpc_mask:
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    .byte 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

    .text
    .globl popcount
    .type popcount, @function
    .p2align 4
popcount:
    # rdi = n, rsi = a, rdx = counts
    vmovdqa .Lpc_lut(%rip), %ymm3
    vmovdqa .Lpc_mask(%rip), %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    xorl    %eax, %eax
    movq    %rdi, %rcx
    andq    $-4, %rcx
    jz      .Ltail

    .p2align 4
.Lloop4:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm4, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2
    vpshufb %ymm1, %ymm3, %ymm1
    vpshufb %ymm2, %ymm3, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1
    vmovdqu %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lloop1:
    vmovq   (%rsi,%rax,8), %xmm0
    vpand   %xmm4, %xmm0, %xmm1
    vpsrlw  $4, %xmm0, %xmm2
    vpand   %xmm4, %xmm2, %xmm2
    vpshufb %xmm1, %xmm3, %xmm1
    vpshufb %xmm2, %xmm3, %xmm2
    vpaddb  %xmm2, %xmm1, %xmm1
    vpsadbw %xmm5, %xmm1, %xmm1
    vmovq   %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
