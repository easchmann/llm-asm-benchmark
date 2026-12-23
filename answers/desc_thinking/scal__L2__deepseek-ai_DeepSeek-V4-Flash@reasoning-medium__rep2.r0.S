.text
.globl scal
scal:
    // void scal(long n, double a, double *x)
    // n in %rdi, a in %xmm0, x in %rsi

    testq   %rdi, %rdi
    jle     .Ldone          // if n <= 0, return

    // broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Lloop4:
    cmpq    $4, %rdi
    jl      .Lremainder
    vmovupd (%rsi), %ymm1         // load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1   // multiply by a
    vmovupd %ymm1, (%rsi)         // store back
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lloop4

.Lremainder:
    cmpq    $2, %rdi
    jl      .Lone
    vmovupd (%rsi), %xmm1         // load 2 doubles
    vmulpd  %xmm0, %xmm1, %xmm1   // multiply by a
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi
    jmp     .Lremainder

.Lone:
    cmpq    $1, %rdi
    jl      .Ldone
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

.Ldone:
    ret

.section .note.GNU-stack,"",@progbits
