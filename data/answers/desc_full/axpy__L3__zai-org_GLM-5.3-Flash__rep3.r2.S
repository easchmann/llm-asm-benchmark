# void axpy(long n, double a, const double *x, double *y)
#
# Computes y[i] += a * x[i] for i in [0, n).
#
# System V AMD64 calling convention:
#   n -> %rdi (integer), a -> %xmm0 (double), x -> %rsi, y -> %rdx
#
# Strategy: main loop processes 4 doubles per iteration with AVX
# (256-bit), remainder (n % 4 elements) handled with scalar AVX ops.
#
# Fix vs. previous version: the "jz" that skips the vector loop must
# test %r8 (n & ~3), not flags from xorl. Previously xorl %eax,%eax
# sat between andq and jz and destroyed the flags, so control flow
# was wrong. Here %rax is zeroed unconditionally and an explicit
# testq %r8, %r8 sets the flags right before the branch.

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0        # ymm0 = {a,a,a,a}  (a in every lane)

    movq    %rdi, %r8                # r8 = n
    andq    $-4, %r8                 # r8 = n - (n % 4): elements for vector loop
    xorl    %eax, %eax               # i = 0
    testq   %r8, %r8                 # set ZF from r8 (after xorl clobbered flags)
    jz      .Ltail                   # n < 4: skip vector loop

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm2   # ymm2 = a * x[i..i+3]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2   # ymm2 += y[i..i+3]
    vmovupd %ymm2, (%rdx,%rax,8)          # y[i..i+3] = ymm2
    addq    $4, %rax
    cmpq    %rax, %r8
    jne     .Lloop4

    # fall through with %rax = n & ~3 (index of first remaining element)
.Ltail:
    andl    $3, %edi                 # edi = n % 4  (rdi still holds original n)
    jz      .Ldone
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1   # xmm1 = a * x[i]
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1   # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rax,8)          # y[i] = xmm1
    addq    $1, %rax
    subl    $1, %edi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
