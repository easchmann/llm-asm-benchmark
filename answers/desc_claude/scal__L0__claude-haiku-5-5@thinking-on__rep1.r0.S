# void scal(long n, double a, double *x)
#   n   : %rdi
#   a   : %xmm0
#   x   : %rsi
# Computes x[i] = a * x[i] for 0 <= i < n, in place.
# Uses SSE2 only. Unaligned loads/stores (movupd) are used, so x need not be 16-byte aligned.

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi              # n <= 0 -> nothing to do
    jle     .Lret

    unpcklpd %xmm0, %xmm0           # xmm0 = {a, a}

    xorq    %rax, %rax              # i = 0
    movq    %rdi, %rdx
    subq    $4, %rdx                # rdx = n - 4
    jl      .Ltail2                 # fewer than 4 elements

    # Main loop: process 4 doubles per iteration while i <= n - 4
.Lloop4:
    movupd  (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  %xmm1, (%rsi,%rax,8)
    movupd  %xmm2, 16(%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jle     .Lloop4

.Ltail2:
    # Remaining elements: rdx = n - i, which is in [0, 3]
    movq    %rdi, %rdx
    subq    %rax, %rdx
    cmpq    $2, %rdx
    jl      .Ltail1
    movupd  (%rsi,%rax,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi,%rax,8)
    addq    $2, %rax

.Ltail1:
    cmpq    %rdi, %rax              # one element left?
    jge     .Lret
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)

.Lret:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
