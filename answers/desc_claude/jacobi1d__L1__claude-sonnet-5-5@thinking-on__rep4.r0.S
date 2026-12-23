    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    movl    $1, %eax
1:
    leaq    4(%rax), %r10
    cmpq    %r9, %r10
    ja      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r9, %rax
    jae     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    -1(%rsi), %r9          # exclusive end index n-1
    vmovsd  .LC3(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3
.Louter:
    PASS    %rdx, %rcx             # B from A
    PASS    %rcx, %rdx             # A from B
    decq    %rdi
    jnz     .Louter
.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
