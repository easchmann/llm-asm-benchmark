    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov $1, %eax
1:
    lea 4(%rax), %r9
    cmp %r8, %r9
    ja 2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd (\src,%rax,8), %ymm0, %ymm0
    vaddpd 8(\src,%rax,8), %ymm0, %ymm0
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
    lea -1(%rsi), %r8          # r8 = n-1 (loop limit)
    mov $0x4008000000000000, %rax
    vmovq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
    mov %rdi, %r10
    test %r10, %r10
    jle 9f
8:
    PASS %rdx, %rcx            # B from A
    PASS %rcx, %rdx            # A from B
    dec %r10
    jnz 8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
