.globl axpy
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    vbroadcastsd %xmm0, %ymm0   # broadcast a to all four lanes

    mov %rdi, %rax
    and $-4, %rax               # rax = n & -4, number of elements for vector loop

    xor %rcx, %rcx              # i = 0

.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    add $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
