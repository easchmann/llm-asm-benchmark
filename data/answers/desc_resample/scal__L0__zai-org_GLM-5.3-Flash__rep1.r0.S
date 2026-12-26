# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x  (System V AMD64 ABI)
# Computes x[i] = a * x[i] for i in [0, n).

    .text
    .globl  scal
    .type   scal, @function

scal:
    # Broadcast the scalar to all lanes: ymm0 = {a,a,a,a}, xmm0 = {a,a}
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %r8           # r8 = remaining element count
    movq    %rsi, %r9           # r9 = current pointer into x

.Lloop4:                        # process 4 doubles (32 bytes) at a time with AVX
    cmpq    $4, %r8
    jb      .Ltail2
    vmovupd (%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lloop4

.Ltail2:                        # process 2 doubles (16 bytes) with SSE2
    cmpq    $2, %r8
    jb      .Lscalar
    movupd  (%r9), %xmm1
    mulpd   %xmm0, %xmm1        # xmm0 lanes are both 'a' after broadcast
    movupd  %xmm1, (%r9)
    addq    $16, %r9
    subq    $2, %r8

.Lscalar:                       # handle remaining 0..3 doubles one at a time
    testq   %r8, %r8
    jz      .Ldone
.Lsloop:
    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    addq    $8, %r9
    subq    $1, %r8
    jnz     .Lsloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
