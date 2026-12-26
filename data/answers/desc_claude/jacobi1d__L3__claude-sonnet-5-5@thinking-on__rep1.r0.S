    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro SWEEP src, dst
    mov     $1, %rax
1:
    lea     4(%rax), %r10
    cmp     %r9, %r10
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    add     $4, %rax
    jmp     1b
2:
    cmp     %r9, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    inc     %rax
    jmp     2b
3:
.endm

jacobi1d:
    mov     %rdi, %r8          # tsteps
    lea     -1(%rsi), %r9      # n-1 (exclusive limit)
    mov     $3, %eax
    vcvtsi2sd %eax, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
    test    %r8, %r8
    jle     9f
8:
    SWEEP   %rdx, %rcx         # B from A
    SWEEP   %rcx, %rdx         # A from B
    dec     %r8
    jnz     8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
