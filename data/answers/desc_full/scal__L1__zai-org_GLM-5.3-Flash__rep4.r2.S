# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
#
# Uses baseline SSE2 only. The main loop handles 4 doubles per
# iteration with two 16-byte vector moves; the tail handles the
# remaining 1..3 elements one at a time with scalar moves.

    .text
    .globl  scal

scal:
    # Broadcast the scalar a into both lanes of xmm0: xmm0 = [a, a]
    unpcklpd    %xmm0, %xmm0

    # Main loop: process 4 doubles per iteration (two 16-byte vectors)
.Lloop4:
    cmp         $4, %rdi
    jl          .Ltail

    movupd      0(%rsi), %xmm1
    movupd      16(%rsi), %xmm2
    mulpd       %xmm0, %xmm1
    mulpd       %xmm0, %xmm2
    movupd      %xmm1, 0(%rsi)
    movupd      %xmm2, 16(%rsi)

    add         $32, %rsi
    sub         $4, %rdi
    jmp         .Lloop4

    # Scalar tail: handle the remaining 1..3 elements one at a time
.Ltail:
    test        %rdi, %rdi
    jz          .Ldone
.Lloop1:
    movsd       (%rsi), %xmm1
    mulsd       %xmm0, %xmm1
    movsd       %xmm1, (%rsi)
    add         $8, %rsi
    dec         %rdi
    jnz         .Lloop1

.Ldone:
    ret

    .section    .note.GNU-stack,"",@progbits
