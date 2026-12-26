    .text
    .globl jacobi1d
    .type jacobi1d, @function

# rdi = tsteps, rsi = n, rdx = A, rcx = B
# One pass computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1..n-2.
# Real division (not multiplication by 1/3) keeps the rounding exact.
.macro PASS src, dst
    mov     $1, %rax
1:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    mov     %r9, %rax
    jmp     1b
2:
    cmp     %r8, %rax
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
    test    %rdi, %rdi
    jle     9f
    lea     -1(%rsi), %r8          # r8 = n-1 (loop limit, exclusive)
    mov     $3, %eax
    vxorpd  %xmm3, %xmm3, %xmm3
    vcvtsi2sd %eax, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3
0:
    PASS    %rdx, %rcx             # B from A
    PASS    %rcx, %rdx             # A from B
    dec     %rdi
    jnz     0b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
