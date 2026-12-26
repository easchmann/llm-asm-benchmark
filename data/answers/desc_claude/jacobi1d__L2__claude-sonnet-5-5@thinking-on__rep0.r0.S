    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS s, d
    movl    $1, %eax
1:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    jg      2f
    vmovupd -8(\s,%rax,8), %ymm1
    vmovupd (\s,%rax,8), %ymm2
    vmovupd 8(\s,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vdivpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\d,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax
    jge     3f
    vmovsd  -8(\s,%rax,8), %xmm1
    vaddsd  (\s,%rax,8), %xmm1, %xmm1
    vaddsd  8(\s,%rax,8), %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (\d,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     9f
    movl    $3, %eax
    vcvtsi2sd %eax, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0
    leaq    -1(%rsi), %r8          # n-1
8:
    PASS    %rdx, %rcx             # B from A
    PASS    %rcx, %rdx             # A from B
    decq    %rdi
    jnz     8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
