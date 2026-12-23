    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [a, a, a, a]

    movq %rdi, %rax                 # rax = n
    shrq $2, %rax                   # vector count = n / 4
    xorl %ecx, %ecx                 # index i = 0

    testq %rax, %rax
    je .Ltail                       # if n < 4, skip vector loop

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm2    # load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2      # multiply by a
    vmovupd %ymm2, (%rsi,%rcx,8)    # store
    addq $4, %rcx                   # i += 4
    decq %rax
    jne .Lloop

.Ltail:
    movq %rdi, %rax
    andq $3, %rax                   # remaining = n % 4
    jz .Ldone

.Ltail_loop:
    movsd (%rsi,%rcx,8), %xmm2      # load one double
    mulsd %xmm0, %xmm2              # multiply by a
    movsd %xmm2, (%rsi,%rcx,8)      # store
    incq %rcx
    decq %rax
    jne .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
