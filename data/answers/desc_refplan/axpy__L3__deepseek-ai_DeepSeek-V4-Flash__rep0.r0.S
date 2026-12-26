    .text
    .globl axpy

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Broadcast a to all 4 double lanes in ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (largest multiple of 4 ≤ n)
    movq %rdi, %rax
    andq $-4, %rax

    # Vector loop: i = 0 to rax-1 step 4
    xorl %ecx, %ecx              # i = 0
    cmpq %rax, %rcx
    jae .Lscalar                 # if i >= rax go to scalar

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1 # load x[i..i+3] unaligned
    vmulpd %ymm0, %ymm1, %ymm1   # ymm1 = a * x[i..i+3]
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1 # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8) # store back to y[i..i+3]

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvector

.Lscalar:
    # Scalar loop: i from rax to n-1
    cmpq %rdi, %rcx
    jae .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rcx,8), %xmm1  # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1   # xmm1 = a * x[i]
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1 # + y[i]
    vmovsd %xmm1, (%rdx,%rcx,8)  # store back to y[i]

    incq %rcx
    cmpq %rdi, %rcx
    jb .Lscalar_loop

.Ldone:
    vzeroupper
    ret
