    .text
    .globl  scal
    .type   scal, @function
# void scal(long n, double a, double *x)
# System V AMD64: n -> %rdi, a -> %xmm0, x -> %rsi
# Computes for each i: x[i] = a * x[i]
scal:
    # Broadcast the scalar multiplier a into all lanes of %ymm1
    vbroadcastsd    %xmm0, %ymm1

    # Main loop: process 4 doubles at a time with AVX
.Lloop4:
    cmp     $4, %rdi
    jl      .Lrem

    vmovupd (%rsi), %ymm2          # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2    # multiply by broadcast a
    vmovupd %ymm2, (%rsi)          # store back
    add     $32, %rsi              # advance pointer by 4 doubles
    sub     $4, %rdi               # decrease count
    jmp     .Lloop4

    # Scalar remainder loop for leftover elements (0..3)
.Lrem:
    test    %rdi, %rdi
    je      .Ldone

    vmulsd  (%rsi), %xmm1, %xmm2   # a * x[i]
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jne     .Lrem

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
