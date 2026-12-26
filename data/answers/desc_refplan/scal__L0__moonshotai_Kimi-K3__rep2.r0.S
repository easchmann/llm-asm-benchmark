    .text
    .globl  scal
    .type   scal, @function

# void scal(long n, double a, double *x)
#   n = rdi, a = xmm0, x = rsi
scal:
    vbroadcastsd %xmm0, %ymm0     # ymm0 = {a, a, a, a}
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n & -4 : end of vector part
    xorl    %ecx, %ecx            # i = 0

# vector part: 4 doubles per iteration
.Lvec:
    cmpq    %rax, %rcx
    jge     .Ltail
    vmovupd (%rsi,%rcx,8), %ymm1  # x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1   # a * x[i..i+3]
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec

# scalar tail: remaining 0..3 elements
.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
