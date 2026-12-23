# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm1, %ymm1          # beta in all lanes
    movq    %rsi, %r12
    andq    $-4, %r12                  # nj rounded down to multiple of 4
    xorq    %r10, %r10                 # i = 0

.Li:
    # ---- C[i][:] *= beta ----
    xorl    %eax, %eax
    testq   %r12, %r12
    jz      .Lst
.Ls4:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Ls4
.Lst:
    cmpq    %rsi, %rax
    jae     .Lk0
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst

.Lk0:
    xorq    %r11, %r11                 # k = 0
    movq    %r9, %rbx                  # B row pointer
.Lk:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2 # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
    testq   %r12, %r12
    jz      .Ljt
.Lj4:
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jae     .Lknext
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Lknext:
    leaq    (%rbx,%rsi,8), %rbx        # next row of B
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk

    leaq    (%rcx,%rsi,8), %rcx        # next row of C
    leaq    (%r8,%rdx,8), %r8          # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Li

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
