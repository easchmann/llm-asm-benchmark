# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx
# Uses AVX (256-bit), 4 doubles per iteration; scalar remainder.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rax = n & -4  (end index of the vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = a broadcast to 4 lanes
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i = 0
    xorl    %ecx, %ecx

.Lvector_loop:
    cmpl    %eax, %ecx          # while (i < n4)
    jae     .Lvector_done
    vmovupd (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)    # y[i..i+3] = ymm1
    addl    $4, %ecx
    jmp     .Lvector_loop

.Lvector_done:
.Lscalar_loop:
    cmpl    %edi, %ecx          # while (i < n)
    jae     .Lscalar_done
    vmovsd  (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)    # y[i] = xmm1
    incl    %ecx
    jmp     .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret

    .size axpy, . - axpy
