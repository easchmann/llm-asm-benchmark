# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# SysV: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#       rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = nj rounded down to multiple of 4

    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta broadcast

.Li:
    # ---- C[i][:] *= beta ----
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lbs
.Lbv:
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lbv
.Lbs:
    cmpq    %rsi, %rax
    jae     .Lbdone
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lbs
.Lbdone:

    # ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
    xorl    %r10d, %r10d            # k = 0
    movq    %r9, %r11               # r11 = &B[0][0]
.Lk:
    vmulsd  (%r8,%r10,8), %xmm0, %xmm5   # t = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm5

    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Ljs
.Ljv:
    vmulpd  (%r11,%rax,8), %ymm5, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Ljv
.Ljs:
    cmpq    %rsi, %rax
    jae     .Ljdone
    vmulsd  (%r11,%rax,8), %xmm5, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljs
.Ljdone:
    leaq    (%r11,%rsi,8), %r11     # next row of B
    incq    %r10
    cmpq    %rdx, %r10
    jb      .Lk

    leaq    (%rcx,%rsi,8), %rcx     # next row of C
    leaq    (%r8,%rdx,8), %r8       # next row of A
    decq    %rdi
    jnz     .Li

    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
