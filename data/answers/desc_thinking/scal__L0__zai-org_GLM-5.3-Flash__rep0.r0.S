    .text
    .globl  scal
    .type   scal, @function
# void scal(long n, double a, double *x)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Computes for each i: x[i] = a * x[i]
scal:
    # Broadcast the scalar multiplier a into all lanes of ymm1
    vbroadcastsd    ymm1, xmm0

    # Main loop: process 4 doubles at a time with AVX (unaligned loads OK)
.Lloop4:
    cmp     rdi, 4
    jl      .Lrem

    vmovupd ymm2, [rsi]         # load 4 doubles
    vmulpd  ymm2, ymm2, ymm1    # multiply by broadcast a
    vmovupd [rsi], ymm2         # store back
    add     rsi, 32             # advance pointer by 4 doubles
    sub     rdi, 4              # decrease count
    jmp     .Lloop4

    # Scalar remainder loop for leftover elements (0..3)
.Lrem:
    test    rdi, rdi
    je      .Ldone

    vmulsd  xmm2, xmm1, [rsi]   # a * x[i]
    vmovsd  [rsi], xmm2
    add     rsi, 8
    dec     rdi
    jne     .Lrem

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
