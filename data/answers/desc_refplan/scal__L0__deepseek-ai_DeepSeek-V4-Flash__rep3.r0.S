.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & ~3 (vector end)

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    # Vector loop (4 at a time)
.Lvector:
    cmpq    %rax, %rcx
    jge     .Lscalar_start
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)
    addq    $4, %rcx
    jmp     .Lvector

.Lscalar_start:
    # Scalar tail loop
.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmulsd  (%rsi, %rcx, 8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi, %rcx, 8)
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
