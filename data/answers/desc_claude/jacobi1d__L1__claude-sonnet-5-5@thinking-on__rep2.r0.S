    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov $1, %rax
1:
    lea 4(%rax), %r9
    cmp %r8, %r9
    ja 2f
    vmovupd -8(\src,%rax,8), %ymm0
    vmovupd (\src,%rax,8), %ymm1
    vmovupd 8(\src,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    add $4, %rax
    jmp 1b
2:
    cmp %r8, %rax
    jae 3f
    vmovsd -8(\src,%rax,8), %xmm0
    vaddsd (\src,%rax,8), %xmm0, %xmm0
    vaddsd 8(\src,%rax,8), %xmm0, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (\dst,%rax,8)
    inc %rax
    jmp 2b
3:
.endm

jacobi1d:
    test %rdi, %rdi
    jle 9f
    mov %rdi, %r10
    lea -1(%rsi), %r8
    mov $0x4008000000000000, %rax
    vmovq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
5:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec %r10
    jnz 5b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
