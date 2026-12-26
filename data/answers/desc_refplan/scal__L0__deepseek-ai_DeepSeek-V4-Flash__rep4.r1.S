.globl scal
.text

scal:
    # System V: n in rdi, x in rsi, a in xmm0
    testq   %rdi, %rdi
    jle     .Ldone          # safety: if n <= 0, return

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (round down to multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Vector loop: i = rcx = 0
    xorl    %ecx, %ecx
    cmpq    %rax, %rcx
    jge     .Lscalar

.Lvector:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector

.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar_loop:
    # scalar multiply: xmm1 = x[i] * a (low 64-bit of xmm0)
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi, %rcx, 8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
