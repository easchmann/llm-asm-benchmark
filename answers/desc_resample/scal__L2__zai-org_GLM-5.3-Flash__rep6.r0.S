# void scal(long n, double a, double *x)
# x[i] *= a  for i in [0, n)
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast the scalar to all lanes of %ymm0.
    # After this, the xmm view of %ymm0 also holds [a, a],
    # so %ymm0 serves both the AVX and SSE loops.
    vbroadcastsd %xmm0, %ymm0

    # ---- main loop: 4 doubles (32 bytes) per iteration ----
    .p2align 4
.Lloop4:
    subq    $4, %rdi
    jb      .Lrem_tail4
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    jmp     .Lloop4

.Lrem_tail4:
    addq    $4, %rdi                # restore remainder (0..3)

    # ---- middle loop: 2 doubles (16 bytes) per iteration ----
.Lloop2:
    subq    $2, %rdi
    jb      .Lrem_tail2
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
    jmp     .Lloop2

.Lrem_tail2:
    addq    $2, %rdi                # restore remainder (0..1)

    # ---- tail loop: 1 double (8 bytes) per iteration ----
.Lloop1:
    testq   %rdi, %rdi
    je      .Ldone
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
