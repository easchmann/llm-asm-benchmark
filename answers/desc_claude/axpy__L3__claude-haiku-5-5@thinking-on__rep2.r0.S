/* axpy: y[i] += a * x[i] for i in [0, n)
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
 *
 * Uses AVX (ymm, 4 doubles per iteration) for the bulk and SSE2 scalar
 * code for the tail. No FMA is used, so each element is computed as
 * round(y + round(a * x)), matching a plain scalar loop.
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Lret

    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}

    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = n rounded down to multiple of 4
    xorl    %eax, %eax              # i = 0

.Lvec:
    cmpq    %rcx, %rax
    jge     .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm2    # ymm2 = x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = a * x[i..i+3]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2   # ymm2 += y[i..i+3]
    vmovupd %ymm2, (%rdx,%rax,8)    # store y[i..i+3]
    addq    $4, %rax
    jmp     .Lvec

.Lvec_done:
    vzeroupper                      # clear upper ymm state before SSE code

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lret
    movsd   (%rsi,%rax,8), %xmm2    # xmm2 = x[i]
    mulsd   %xmm0, %xmm2            # xmm2 = a * x[i]
    addsd   (%rdx,%rax,8), %xmm2    # xmm2 += y[i]
    movsd   %xmm2, (%rdx,%rax,8)    # y[i] = xmm2
    incq    %rax
    jmp     .Ltail

.Lret:
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
