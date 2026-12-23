    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    # Compute rax = n & -4  (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to all four lanes of ymm0 (and lower lane of xmm0)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: iterate i = 0, 4, 8, ... while i < rax
    xorl    %ecx, %ecx          # i = 0
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    # Load x + 8*i (128-bit or 256-bit? we use 256-bit since we have ymm)
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmulsd  %xmm0, (%rsi,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
