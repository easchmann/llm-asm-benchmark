    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64: rdi=n, rsi=x, xmm0=a

    # Broadcast scalar a to all 4 lanes of ymm0
    vinsertf128 $0, %xmm0, %xmm0, %ymm0
    vpermilps $0, %xmm0, %ymm0, %ymm0

    # rax = n & ~3 (number of elements in vector part)
    movq %rdi, %rax
    andq $-4, %rax

    # i = 0
    xorq %rcx, %rcx

    # Vector part: 4 doubles per iteration
    # Only run if rax != 0 (i.e., n >= 4)
    testq %rax, %rax
    jz .Ltail_start

.Lvec_loop:
    # byte offset = 8 * rcx
    movq %rcx, %r8
    salq $3, %r8
    leaq (%rsi,%r8), %r9

    vmovupd (%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvec_loop

.Ltail_start:
    # Scalar tail: process remaining elements from rcx to n-1
    cmpq %rdi, %rcx
    jge .Ldone

.Ltail_loop:
    movq %rcx, %r8
    salq $3, %r8
    leaq (%rsi,%r8), %r9

    movsd (%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9)

    incq %rcx
    cmpq %rdi, %rcx
    jb .Ltail_loop

.Ldone:
    vzeroupper
    ret
