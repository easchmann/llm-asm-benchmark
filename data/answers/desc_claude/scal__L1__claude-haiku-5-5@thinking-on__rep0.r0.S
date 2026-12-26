# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
#   for i in [0, n): x[i] *= a
#
# Uses SSE2 only (no AVX-512). Main loop handles 8 doubles per iteration,
# then a 2-wide loop, then a scalar tail. Unaligned loads/stores are used,
# so x does not need to be aligned.

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Lret

    unpcklpd %xmm0, %xmm0           # xmm0 = [a, a]

    xorq    %rax, %rax              # rax = i (element index)
    movq    %rdi, %r8
    andq    $-8, %r8                # r8 = n rounded down to a multiple of 8

.Lloop8:
    cmpq    %r8, %rax
    jae     .Lloop2_check
    movupd  (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    movupd  32(%rsi,%rax,8), %xmm3
    movupd  48(%rsi,%rax,8), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, (%rsi,%rax,8)
    movupd  %xmm2, 16(%rsi,%rax,8)
    movupd  %xmm3, 32(%rsi,%rax,8)
    movupd  %xmm4, 48(%rsi,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

.Lloop2_check:
    # Process pairs while i + 2 <= n
.Lloop2:
    leaq    2(%rax), %r9
    cmpq    %rdi, %r9
    ja      .Lloop1_check
    movupd  (%rsi,%rax,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi,%rax,8)
    movq    %r9, %rax
    jmp     .Lloop2

.Lloop1_check:
    # Handle at most one remaining element
.Lloop1:
    cmpq    %rdi, %rax
    jae     .Lret
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lloop1

.Lret:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
