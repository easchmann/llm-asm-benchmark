    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1
    xorl %ecx, %ecx

    cmpq $16, %rdi
    jb .Lsetup4

    movq %rdi, %rdx
    andq $-16, %rdx

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd 64(%rsi,%rcx,8), %ymm4
    vmovupd 96(%rsi,%rcx,8), %ymm5

    vmulpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm1, %ymm5, %ymm5

    vmovupd %ymm2,   (%rsi,%rcx,8)
    vmovupd %ymm3, 32(%rsi,%rcx,8)
    vmovupd %ymm4, 64(%rsi,%rcx,8)
    vmovupd %ymm5, 96(%rsi,%rcx,8)

    addq $16, %rcx
    cmpq %rdx, %rcx
    jb .Lloop16

    cmpq %rdi, %rcx
    jae .Ldone

.Lsetup4:
    movq %rdi, %rax
    andq $-4, %rax
    cmpq %rax, %rcx
    jae .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lloop4

.Ltail:
    cmpq %rdi, %rcx
    jae .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx,8)

    incq %rcx
    cmpq %rdi, %rcx
    jb .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
