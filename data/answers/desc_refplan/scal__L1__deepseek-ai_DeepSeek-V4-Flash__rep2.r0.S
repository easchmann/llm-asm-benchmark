    .text
    .globl scal
scal:
    # rdi = n, rsi = x, xmm0 = a

    # Broadcast a to all elements of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector count: n & -4
    movq %rdi, %rax
    andq $-4, %rax

    # Vector loop
    xorl %ecx, %ecx          # i = 0
.Lvector_loop:
    cmpq %rax, %rcx
    jae .Lscalar_loop_start
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop_start:
    # Scalar tail loop
    cmpq %rdi, %rcx
    jae .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .Lscalar_loop_start

.Ldone:
    vzeroupper
    ret
