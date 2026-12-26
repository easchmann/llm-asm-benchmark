# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
#
# The previous version's bug: the main loop only loaded/stored TWO xmm
# registers (4 doubles = 32 bytes) per iteration, but subtracted 8 from
# the counter and advanced the pointer by 32 bytes / 8 doubles. This
# skipped and corrupted every other group of 4 elements.
#
# Fix: the loop counter/pointer now advance by exactly the number of
# elements actually processed (4 doubles = 2 xmm registers = 32 bytes).
#
# Only baseline SSE2 is used (guaranteed on x86-64), no AVX-512.

    .text
    .globl scal

scal:
    # Broadcast the scalar a into both lanes of xmm0: xmm0 = [a, a]
    unpcklpd     %xmm0, %xmm0

    # Main loop: process 4 doubles per iteration (two 16-byte vectors)
.Lloop4:
    cmp          $4, %rdi
    jl           .Ltail

    movupd       0(%rsi), %xmm1
    movupd       16(%rsi), %xmm2
    mulpd        %xmm0, %xmm1
    mulpd        %xmm0, %xmm2
    movupd       %xmm1, 0(%rsi)
    movupd       %xmm2, 16(%rsi)

    add          $32, %rsi
    sub          $4, %rdi
    jmp          .Lloop4

    # Scalar tail: handle the remaining 1..3 elements one at a time
.Ltail:
    test         %rdi, %rdi
    jz           .Ldone
.Lloop1:
    movsd        (%rsi), %xmm1
    mulsd        %xmm0, %xmm1
    movsd        %xmm1, (%rsi)
    add          $8, %rsi
    dec          %rdi
    jnz          .Lloop1

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits

```
