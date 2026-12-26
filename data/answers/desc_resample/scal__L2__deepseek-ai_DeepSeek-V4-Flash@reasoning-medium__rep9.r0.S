.text
.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    xorq %rcx, %rcx                # index i = 0
    movq %rdi, %r8
    andq $-4, %r8                  # r8 = n & ~3 -> number of full 4-element groups

    cmpq %r8, %rcx
    jge .Ltail

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)   # store back
    addq $4, %rcx
    cmpq %r8, %rcx
    jl .Lloop

.Ltail:
    cmpq %rdi, %rcx
    jge .Ldone

.Ltail_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jl .Ltail_loop

.Ldone:
    vzeroupper
    ret
