/* scal: x = a * x, elementwise, for a vector of n doubles. */
/* void scal(long n, double a, double *x)                    */
/* RDI = n, XMM0 = a, RSI = x                                */

    .text
    .globl scal
scal:
    /* Broadcast the scalar a into all lanes of a YMM register. */
    vbroadcastsd    %xmm0, %ymm0

.Lmain_loop:
    /* Process 16 doubles per iteration using four YMM registers. */
    cmpq    $16, %rdi
    jl      .Lxmm_loop

    vmulpd  0(%rsi),  %ymm0, %ymm1
    vmulpd  32(%rsi), %ymm0, %ymm2
    vmulpd  64(%rsi), %ymm0, %ymm3
    vmulpd  96(%rsi), %ymm0, %ymm4

    vmovupd %ymm1, 0(%rsi)
    vmovupd %ymm2, 32(%rsi)
    vmovupd %ymm3, 64(%rsi)
    vmovupd %ymm4, 96(%rsi)

    addq    $128, %rsi
    subq    $16, %rdi
    jmp     .Lmain_loop

.Lxmm_loop:
    /* Process 4 doubles per iteration using one XMM register. */
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmulpd  0(%rsi), %xmm0, %xmm1
    vmovupd %xmm1, 0(%rsi)

    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lxmm_loop

.Lscalar_loop:
    /* Handle the remaining 1-3 elements one double at a time. */
    testq   %rdi, %rdi
    je      .Ldone

    vmulsd  0(%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, 0(%rsi)

    addq    $8, %rsi
    subq    $1, %rdi
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
