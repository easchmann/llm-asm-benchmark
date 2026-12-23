.globl axpy
.text
.p2align 4
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      /* ymm0 = a broadcast to 4 doubles */

    xorq    %rcx, %rcx
    movq    %rdi, %r8
    andq    $-4, %r8               /* r8 = n rounded down to multiple of 4 */

    cmpq    %r8, %rcx
    jge     .Lrem

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   /* x[i..i+3] */
    vmovupd (%rdx,%rcx,8), %ymm2   /* y[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm3    /* ymm3 = a * x */
    vaddpd  %ymm2, %ymm3, %ymm3    /* ymm3 = a*x + y */
    vmovupd %ymm3, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Lrem:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lrem_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lrem_loop

.Ldone:
    vzeroupper
    ret
