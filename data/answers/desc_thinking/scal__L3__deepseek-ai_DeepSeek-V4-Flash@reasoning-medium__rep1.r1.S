    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq %rdi, %rdi
    jle .Lret_zero

    # Save scalar a in xmm2 (since xmm0 will be clobbered by vector loads)
    vmovsd %xmm0, %xmm0, %xmm2
    # Broadcast a to all 4 double lanes in ymm1
    vbroadcastsd %xmm0, %ymm1

    # Process n & ~3 elements in the vector loop
    movq %rdi, %rax
    andq $-4, %rax
    xorl %edx, %edx                 # i = 0

    testq %rax, %rax
    jz .Lscalar

.Lvector_loop:
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq $4, %rdx
    cmpq %rax, %rdx
    jl .Lvector_loop

.Lscalar:
    # Handle the remaining 0..3 elements
    movq %rdi, %rcx
    subq %rdx, %rcx                 # remaining = n - i
    jle .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rdx,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
.Lret_zero:
    ret
.size scal, .-scal
