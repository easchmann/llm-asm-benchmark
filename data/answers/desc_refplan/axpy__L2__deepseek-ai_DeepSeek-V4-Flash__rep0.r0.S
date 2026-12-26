.globl axpy
axpy:
    # Save n for scalar loop (rdi)
    movq %rdi, %r8

    # Round n down to multiple of 4: rax = n & -4
    movq %rdi, %rax
    andq $-4, %rax

    # Broadcast a in ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop counter (rcx) initially 0
    xorl %ecx, %ecx
    cmpq %rax, %rcx
    jge .Lscalar

.Lvector:
    # Load x[rcx..rcx+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Load y[rcx..rcx+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    # Add
    vaddpd %ymm2, %ymm1, %ymm1
    # Store y[rcx..rcx+3]
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector

.Lscalar:
    # scalar loop: rcx already equals rax
    cmpq %r8, %rcx
    jge .Ldone
.Lscalar_loop:
    # y[i] += a * x[i]
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r8, %rcx
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
