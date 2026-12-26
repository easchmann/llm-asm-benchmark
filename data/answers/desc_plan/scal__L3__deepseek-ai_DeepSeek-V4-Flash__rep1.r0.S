.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    
    # Compute n_vectors = n / 4 and remainder = n % 4
    movq %rdi, %rax
    shrq $2, %rax          # n / 4
    movq %rdi, %rcx
    andq $3, %rcx          # n % 4

    # Broadcast a to all 4 lanes in ymm1
    vmovddup %xmm0, %xmm1          # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [a, a, a, a]

    # Vector loop: process 4 doubles at a time
    testq %rax, %rax
    jz .Lscalar_loop
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rax
    jnz .Lvector_loop

.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone
.Lscalar_iter:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_iter

.Ldone:
    ret
