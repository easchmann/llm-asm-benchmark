    .text
    .globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    xorq %rax, %rax              # i = 0

    # Check if n >= 4 to run vector path
    cmpq $4, %rdi
    jb   .Ltail

    vbroadcastsd %xmm0, %ymm1    # ymm1 = [a, a, a, a]

    movq %rdi, %rcx
    andq $-4, %rcx               # rcx = n & ~3 (number of elements in vector loop)

.Lvec:
    vmulpd (%rsi, %rax, 8), %ymm1, %ymm2   # a * x[i..i+3]
    vaddpd (%rdx, %rax, 8), %ymm2, %ymm2   # + y[i..i+3]
    vmovupd %ymm2, (%rdx, %rax, 8)         # store y
    addq $4, %rax
    cmpq %rcx, %rax
    jb   .Lvec

    vzeroupper                   # avoid AVX-SSE transition penalty

.Ltail:
    # process remaining (n % 4) elements scalar
    cmpq %rdi, %rax
    jae  .Ldone

.Lscalar:
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx, %rax, 8), %xmm1
    movsd %xmm1, (%rdx, %rax, 8)
    incq %rax
    cmpq %rdi, %rax
    jb   .Lscalar

.Ldone:
    ret
