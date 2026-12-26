.globl axpy
.text

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Broadcast a into all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (round down to multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax

    # rcx = i = 0
    xorl %ecx, %ecx

    # Vector loop: process 4 doubles at a time
1:
    cmpq %rax, %rcx
    jge 2f
    vmovupd (%rsi, %rcx, 8), %ymm1   # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1       # multiply by a
    vaddpd (%rdx, %rcx, 8), %ymm1, %ymm1  # add y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)   # store back to y
    addq $4, %rcx
    jmp 1b

2:
    # Scalar loop: handle remaining n % 4 elements
    cmpq %rdi, %rcx
    jge 3f
    vmovsd (%rsi, %rcx, 8), %xmm1    # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1       # multiply by a (low lane)
    vaddsd (%rdx, %rcx, 8), %xmm1, %xmm1  # add y[i]
    vmovsd %xmm1, (%rdx, %rcx, 8)    # store y[i]
    incq %rcx
    jmp 2b

3:
    vzeroupper
    ret
