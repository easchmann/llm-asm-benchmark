# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Only baseline SSE2 is used (guaranteed on x86-64), no AVX-512.

    .text
    .globl scal

scal:
    # Broadcast the scalar a into both lanes of xmm1: xmm1 = [a, a]
    unpcklpd     %xmm0, %xmm0
    movapd       %xmm0, %xmm1

    # Main loop: process 8 doubles per iteration (two 16-byte vectors)
.Lloop8:
    cmp          $8, %rdi
    jl           .Ltail

    movupd       0(%rsi), %xmm2
    movupd       16(%rsi), %xmm3
    mulpd        %xmm1, %xmm2
    mulpd        %xmm1, %xmm3
    movupd       %xmm2, 0(%rsi)
    movupd       %xmm3, 16(%rsi)

    add          $32, %rsi
    sub          $8, %rdi
    jmp          .Lloop8

    # Scalar tail: handle the remaining 1..7 elements one at a time
.Ltail:
    test         %rdi, %rdi
    jz           .Ldone
.Lloop1:
    movsd        (%rsi), %xmm2
    mulsd        %xmm1, %xmm2
    movsd        %xmm2, (%rsi)
    add          $8, %rsi
    dec          %rdi
    jnz          .Lloop1

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits
