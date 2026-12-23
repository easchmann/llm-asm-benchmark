# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i]  for i in [0, n)
#
# System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx
# Uses AVX (256-bit) for the main loop, scalar for the remainder.
# (Bug fix: %rax must be zeroed before jumping to the tail when n < 4,
#  since the tail loop indexes with %rax.)

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0        # ymm0 = {a,a,a,a}

    # r8 = number of elements processed in 4-wide vector chunks (n & ~3)
    movq    %rdi, %r8
    andq    $-4, %r8
    xorl    %eax, %eax                # i = 0 (unconditionally)
    jz      .Ltail                    # n < 4: skip vector loop

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm2   # t = a * x[i..i+3]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2   # t += y[i..i+3]
    vmovupd %ymm2, (%rdx,%rax,8)          # y[i..i+3] = t
    addq    $4, %rax
    cmpq    %rax, %r8
    jne     .Lloop4

.Ltail:
    # remainder count = n & 3
    andl    $3, %edi
    jz      .Ldone
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1   # t = a * x[i]
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1   # t += y[i]
    vmovsd  %xmm1, (%rdx,%rax,8)          # y[i] = t
    addq    $1, %rax
    subl    $1, %edi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
