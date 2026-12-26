    .section .text
    .globl axpy
    .type   axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y
#
# Computes: y[i] = a * x[i] + y[i] for i in [0, n)
#
# Uses AVX: broadcast the scalar, process 4 doubles per iteration
# with a vector loop, then handle the remainder scalarily.

axpy:
    # Broadcast 'a' into all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

.Lvector_loop:
    cmpq    $4, %rdi            # at least 4 doubles left?
    jb      .Lscalar_prep       # no -> handle remainder scalarily

    vmovupd (%rsi), %ymm1       # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1 # x * a
    vaddpd  (%rdx), %ymm1, %ymm1# += y
    vmovupd %ymm1, (%rdx)       # store back to y

    addq    $32, %rsi           # advance x by 4 doubles
    addq    $32, %rdx           # advance y by 4 doubles
    subq    $4, %rdi            # n -= 4
    jmp     .Lvector_loop

.Lscalar_prep:
    testq   %rdi, %rdi
    je      .Ldone              # n == 0 -> finished

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       # load one double from x
    vmulsd  %xmm0, %xmm1, %xmm1 # x * a
    vaddsd  (%rdx), %xmm1, %xmm1# += y
    vmovsd  %xmm1, (%rdx)       # store back to y

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
