/* axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 */
    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a] (also sets xmm0 = [a, a])
    xorl    %eax, %eax            # i = 0

    movq    %rdi, %rcx
    andq    $-4, %rcx             # rcx = n rounded down to a multiple of 4
    je      .Ltail_check          # n < 4: no vector iterations

.Lvec:                            # process 4 doubles per iteration
    vmovupd (%rsi,%rax,8), %ymm1  # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1   # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rax,8)  # y[i..i+3] = a*x[i..i+3] + y[i..i+3]
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec

.Ltail_check:
    cmpq    %rdi, %rax            # any leftover elements (n mod 4)?
    jae     .Ldone

.Ltail:                           # scalar remainder loop
    vmovsd  (%rsi,%rax,8), %xmm1  # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = a * x[i]
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1   # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rax,8)  # y[i] = a*x[i] + y[i]
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    vzeroupper                    # avoid AVX/SSE transition penalties
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
