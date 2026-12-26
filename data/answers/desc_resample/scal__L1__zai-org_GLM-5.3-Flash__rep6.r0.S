# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i = 0 .. n-1
# System V AMD64: n in rdi, a in xmm0, x in rsi

    .text
    .globl  scal
    .type   scal, @function

scal:
    # Broadcast the scalar multiplier a to all lanes of a ymm register.
    vbroadcastsd    %xmm0, %ymm0

    # Main loop: process 4 doubles (32 bytes) per iteration with AVX.
.Lloop4:
    cmpq    $4, %rdi            # n >= 4 ?
    jl      .Ltail

    vmovupd (%rsi), %ymm1       # load 4 doubles (may be unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rsi)       # store back
    addq    $32, %rsi           # advance pointer
    subq    $4, %rdi            # n -= 4
    jmp     .Lloop4

    # Tail: handle remaining 1..3 elements scalarly with SSE/AVX scalar ops.
.Ltail:
    testq   %rdi, %rdi
    jle     .Ldone
.Ltailloop:
    vmulsd  (%rsi), %xmm0, %xmm1    # xmm1 = a * x[i]
    vmovsd  %xmm1, (%rsi)           # store back
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltailloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
