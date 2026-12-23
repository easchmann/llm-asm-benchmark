    .text
    .globl  scal
    .type   scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    vbroadcastsd %xmm0, %ymm0        # ymm0 = {a, a, a, a}; xmm0 lane still = a
    movq    %rdi, %rax
    andq    $-4, %rax                # rax = n & -4 (end of vector part)
    xorq    %rcx, %rcx               # i = 0

    # Vector part: process 4 doubles per iteration
.Lvec:
    cmpq    %rax, %rcx
    jae     .Ltail
    vmovupd (%rsi,%rcx,8), %ymm1     # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1      # x[i..i+3] * a
    vmovupd %ymm1, (%rsi,%rcx,8)     # store back
    addq    $4, %rcx
    jmp     .Lvec

    # Scalar tail: remaining 0-3 elements
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1     # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)     # store back
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
