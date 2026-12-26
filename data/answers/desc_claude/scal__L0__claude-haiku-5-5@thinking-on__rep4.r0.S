# void scal(long n, double a, double *x)
# n  -> %rdi, a -> %xmm0, x -> %rsi
# x[i] = a * x[i] for 0 <= i < n. SSE2 only, no AVX-512, no calls.

    .text
    .globl scal
    .type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret                   # n <= 0: nothing to do

    unpcklpd %xmm0, %xmm0           # xmm0 = {a, a}

    # Main loop: 8 doubles (64 bytes) per iteration.
    movq    %rdi, %rax
    shrq    $3, %rax                # rax = n / 8
    je      .Lpairs_setup

    .p2align 4
.Lblock8:
    movupd  0(%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  32(%rsi), %xmm3
    movupd  48(%rsi), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, 0(%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)
    addq    $64, %rsi
    decq    %rax
    jnz     .Lblock8

.Lpairs_setup:
    # Remaining n & 7 elements: process pairs first.
    movq    %rdi, %rax
    andq    $7, %rax
    shrq    $1, %rax                # rax = (n & 7) / 2
    je      .Ltail

    .p2align 4
.Lpair:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    decq    %rax
    jnz     .Lpair

.Ltail:
    # One leftover element if n is odd.
    testq   $1, %rdi
    je      .Lret
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

.Lret:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
