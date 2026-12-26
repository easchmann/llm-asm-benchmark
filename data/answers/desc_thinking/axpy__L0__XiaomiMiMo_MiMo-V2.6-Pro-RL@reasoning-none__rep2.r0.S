    .text
    .globl axpy
axpy:
    vbroadcastsd %xmm0, %ymm1         # ymm1 = [a, a, a, a] (4 doubles)

    movq %rdi, %rcx                   # rcx = n (loop counter)
    andq $-4, %rcx                    # rcx = number of 4-element steps
    jz   .Ltail

    xorq %rax, %rax                   # i = 0

.Lvec:
    vmulpd (%rsi, %rax, 8), %ymm1, %ymm2   # a * x[i..i+3]
    vaddpd (%rdx, %rax, 8), %ymm2, %ymm2   # + y[i..i+3]
    vmovupd %ymm2, (%rdx, %rax, 8)         # store y
    addq $4, %rax
    cmpq %rcx, %rax
    jb   .Lvec

    vzeroupper                        # avoid AVX-SSE transition penalty

.Ltail:
    # process remaining 1-3 elements with scalar SSE2
    movq %rdi, %rcx                   # rcx = n
    andq $3, %rcx                     # rcx = n % 4
    jz   .Ldone

    leaq (%rsi, %rax, 8), %rsi         # x pointer at unset position
    leaq (%rdx, %rax, 8), %rdx         # y pointer at unset position
    xorq %rax, %rax

.Lscalar:
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%rdx, %rax, 8), %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    incq %rax
    cmpq %rcx, %rax
    jb   .Lscalar

.Ldone:
    ret
