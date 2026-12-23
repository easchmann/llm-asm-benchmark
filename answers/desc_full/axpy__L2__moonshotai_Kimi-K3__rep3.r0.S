    .text
    .globl  axpy
    .type   axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    vbroadcastsd %xmm0, %ymm2        # ymm2 = {a, a, a, a}

    movq    %rdi, %r8
    shrq    $2, %rdi                 # rdi = n / 4  (full 4-wide iterations)
    andq    $3, %r8                  # r8  = n % 4  (scalar remainder)

    testq   %rdi, %rdi
    jz      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm3            # load x[i..i+3]
    vmulpd  %ymm2, %ymm3, %ymm3      # a * x
    vaddpd  (%rdx), %ymm3, %ymm3     # a*x + y
    vmovupd %ymm3, (%rdx)            # store y
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lloop4

.Ltail:
    testq   %r8, %r8
    jz      .Ldone

    .p2align 4
.Lloop1:
    vmovsd  (%rsi), %xmm3            # load x[i]
    vmulsd  %xmm3, %xmm0, %xmm3      # a * x[i]
    vaddsd  (%rdx), %xmm3, %xmm3     # a*x[i] + y[i]
    vmovsd  %xmm3, (%rdx)            # store y[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
