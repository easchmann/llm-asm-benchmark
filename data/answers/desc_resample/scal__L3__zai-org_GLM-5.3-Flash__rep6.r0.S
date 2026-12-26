# void scal(long n, double a, double *x)
# Multiply every element of x by a, in place.
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
    .type scal, @function
scal:
    # ymm1 = a broadcast to all lanes
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rax                 # rax = n
    movq %rsi, %r8                  # r8 = x (base pointer)

    movq %rax, %rdx
    andq $-16, %rdx                 # rdx = (n / 16) * 16, number of doubles handled in main loop
    leaq (%r8,%rdx,8), %r9          # r9 = x + rdx (pointer to remaining tail elements)

    movq %rax, %rcx
    andq $15, %rcx                  # rcx = n % 16, remaining element count (0..15)

    xorl %eax, %eax                 # loop offset in doubles

.Lmain:
    # process 16 doubles (4 x 32-byte vectors) per iteration
    vmulpd    (%r8,%rax,8), %ymm1, %ymm0
    vmulpd  32(%r8,%rax,8), %ymm1, %ymm2
    vmulpd  64(%r8,%rax,8), %ymm1, %ymm3
    vmulpd  96(%r8,%rax,8), %ymm1, %ymm4
    vmovupd  %ymm0,   (%r8,%rax,8)
    vmovupd  %ymm2, 32(%r8,%rax,8)
    vmovupd  %ymm3, 64(%r8,%rax,8)
    vmovupd  %ymm4, 96(%r8,%rax,8)
    addq $16, %rax
    cmpq %rdx, %rax
    jb .Lmain

    # ---- tail: rcx elements starting at r9 ----
    cmpq $8, %rcx
    jb .Lt4
    vmovupd  (%r9), %xmm0
    vmovupd  (%r9), %ymm0
    vmulpd   %ymm1, %ymm0, %ymm0
    vmovupd  %ymm0, (%r9)
    addq $8, %r9
    subq $8, %rcx
.Lt4:
    cmpq $4, %rcx
    jb .Ls
    vmovupd  (%r9), %xmm0
    vmulpd   %xmm1, %xmm0, %xmm0
    vmovupd  %xmm0, (%r9)
    addq $4, %r9
    subq $4, %rcx
.Ls:
    testq %rcx, %rcx
    jz .Ldone
.Lscalar:
    vmovsd   (%r9), %xmm0
    vmulsd   %xmm1, %xmm0, %xmm0
    vmovsd   %xmm0, (%r9)
    addq $8, %r9
    decq %rcx
    jnz .Lscalar
.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
