    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    movq $1, %r8
    leaq -1(%rsi), %r9          # limit = n-1
    leaq -4(%r9), %r10          # vector loop while i <= n-5
1:
    cmpq %r10, %r8
    jg 2f
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd (\src,%r8,8), %ymm0, %ymm0
    vaddpd 8(\src,%r8,8), %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    addq $4, %r8
    jmp 1b
2:
    cmpq %r9, %r8
    jge 3f
    vmovsd -8(\src,%r8,8), %xmm0
    vaddsd (\src,%r8,8), %xmm0, %xmm0
    vaddsd 8(\src,%r8,8), %xmm0, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (\dst,%r8,8)
    incq %r8
    jmp 2b
3:
.endm

jacobi1d:
    vxorpd %xmm3, %xmm3, %xmm3
    movl $3, %eax
    vcvtsi2sd %rax, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
4:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    decq %rdi
    jnz 4b
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
