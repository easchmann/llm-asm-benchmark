.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq %rdi, %rdi
    jle .Lreturn                     # if n <= 0, exit

    # Broadcast scalar a to all 4 double lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # n4 = n & ~3  (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax
    jz .Ltail_start

    # Vector loop: process 4 doubles at a time
    xorl %ecx, %ecx                  # i = 0
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm0     # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm0       # multiply by a
    vmovupd %ymm0, (%rsi,%rcx,8)     # store result
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lloop4

.Ltail_start:
    # remainder = n - n4
    movq %rdi, %rdx
    subq %rax, %rdx
    jz .Lreturn

    # pointer to tail elements: &x[n4]
    leaq (%rsi,%rax,8), %r8
    xorl %eax, %eax                  # j = 0
.Ltail_loop:
    movsd (%r8,%rax,8), %xmm0        # load one double
    vmulsd %xmm0, %xmm1, %xmm0       # multiply by a
    movsd %xmm0, (%r8,%rax,8)        # store result
    incq %rax
    cmpq %rax, %rdx
    jne .Ltail_loop

.Lreturn:
    vzeroupper                       # clear upper YMM state
    ret
