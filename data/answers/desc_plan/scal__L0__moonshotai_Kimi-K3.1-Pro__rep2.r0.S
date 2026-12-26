    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1
    xorl %eax, %eax
    movq %rdi, %rcx
    andq $-4, %rcx

    .p2align 4
.Lvector_loop:
    cmpq %rcx, %rax
    jge .Lscalar_tail
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq $4, %rax
    jmp .Lvector_loop

.Lscalar_tail:
    cmpq %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax,8)
    incq %rax
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
