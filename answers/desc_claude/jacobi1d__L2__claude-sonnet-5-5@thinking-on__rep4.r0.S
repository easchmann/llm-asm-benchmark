    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov $1, %r8
1:
    lea 4(%r8), %rax
    cmp %r9, %rax
    jg 2f
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd (\src,%r8,8), %ymm0, %ymm0
    vaddpd 8(\src,%r8,8), %ymm0, %ymm0
    vdivpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    add $4, %r8
    jmp 1b
2:
    cmp %r9, %r8
    jge 3f
    vmovsd -8(\src,%r8,8), %xmm0
    vaddsd (\src,%r8,8), %xmm0, %xmm0
    vaddsd 8(\src,%r8,8), %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (\dst,%r8,8)
    inc %r8
    jmp 2b
3:
.endm

jacobi1d:
    test %rdi, %rdi
    jle 9f
    lea -1(%rsi), %r9
    mov $3, %eax
    vxorpd %xmm15, %xmm15, %xmm15
    vcvtsi2sd %eax, %xmm15, %xmm15
    vbroadcastsd %xmm15, %ymm15
4:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec %rdi
    jnz 4b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
