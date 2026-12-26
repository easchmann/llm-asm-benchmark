.file "scal.S"
.text
.globl scal
.type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x

    movq %rdi, %rax         # rax = n
    movq %rax, %rcx         # rcx = n
    andq $3, %rcx           # rcx = n % 4
    shrq $2, %rax           # rax = n / 4

    testq %rax, %rax
    jz  .Lremainder

    # broadcast a to all double lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl %r8d, %r8d         # i = 0

.Lblock_loop:
    vmovupd (%rsi,%r8,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1    # ymm1 = a * ymm1
    vmovupd %ymm1, (%rsi,%r8,8)
    addq $4, %r8
    decq %rax
    jnz .Lblock_loop

.Lremainder:
    testq %rcx, %rcx
    jz .Ldone
    movq %rcx, %rax         # remainder count

.Lscalar_loop:
    movsd (%rsi,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%r8,8)
    incq %r8
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
