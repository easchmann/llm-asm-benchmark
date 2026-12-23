/* void axpy(long n, double a, const double *x, double *y)
 *   y[i] += a * x[i]  for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 * Uses SSE2 only (no AVX-512, no FMA). Unrolled by 4 with a 2-wide
 * and scalar tail. Does not call any other function.
 */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    unpcklpd %xmm0, %xmm0           # xmm0 = {a, a}

    xorl    %ecx, %ecx              # i = 0

.Lvec4:
    leaq    4(%rcx), %r9
    cmpq    %rdi, %r9               # need i+4 <= n
    jg      .Lvec2
    movupd  (%rsi,%rcx,8), %xmm1
    movupd  16(%rsi,%rcx,8), %xmm2
    mulpd   %xmm0, %xmm1            # a*x[i..i+1]
    mulpd   %xmm0, %xmm2            # a*x[i+2..i+3]
    movupd  (%rdx,%rcx,8), %xmm3
    movupd  16(%rdx,%rcx,8), %xmm4
    addpd   %xmm1, %xmm3            # y += a*x
    addpd   %xmm2, %xmm4
    movupd  %xmm3, (%rdx,%rcx,8)
    movupd  %xmm4, 16(%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec4

.Lvec2:
    leaq    2(%rcx), %r9
    cmpq    %rdi, %r9               # need i+2 <= n
    jg      .Ltail
    movupd  (%rsi,%rcx,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdx,%rcx,8), %xmm3
    addpd   %xmm1, %xmm3
    movupd  %xmm3, (%rdx,%rcx,8)
    addq    $2, %rcx

.Ltail:
    cmpq    %rdi, %rcx              # at most one element remains
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rcx,8), %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)

.Ldone:
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
