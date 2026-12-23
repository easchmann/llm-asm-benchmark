# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i in [0, n)
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi

    .text
    .globl scal
    .type  scal, @function

scal:
    # Broadcast scalar a to all lanes of %ymm0 and %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %r8          # n
    movq %rsi, %r9          # x pointer

    # ---- main loop: 4 doubles (32 bytes) per iteration ----
    movq %r8, %rcx
    shrq $2, %rcx           # number of full 4-element blocks
    testq %rcx, %rcx
    je .Lskip32

.Lloop32:
    vmovupd (%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r9
    subq    $1, %rcx
    jnz     .Lloop32

.Lskip32:
    # ---- 2 leftover doubles (16 bytes) ----
    testq $2, %r8
    je .Lskip16

    vmovupd (%r9), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%r9)
    addq    $16, %r9

.Lskip16:
    # ---- 1 leftover double (8 bytes) ----
    testq $1, %r8
    je .Ldone

    vmovsd  (%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
