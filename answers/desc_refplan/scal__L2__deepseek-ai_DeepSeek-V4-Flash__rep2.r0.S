.globl scal
.text

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Broadcast a into ymm0 (4 doubles)
    vbroadcastsd %xmm0, %ymm0

    # Compute rcx = n & ~3  (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax

    # Vector loop counter in rcx
    xorl %ecx, %ecx

    # Vector loop: while (i < rax)
    cmpq %rax, %rcx
    jge .Lscalar_start

.Lvector_loop:
    # load 4 doubles from x + 8*i
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

.Lscalar_start:
    # scalar loop: while (i < n)
    cmpq %rdi, %rcx
    jge .Ldone

.Lscalar_loop:
    # load one double
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
