# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# SysV: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    vbroadcastsd %xmm1, %ymm5        # beta broadcast
    movq    %rsi, %rbx
    andq    $-4, %rbx                # nj rounded down to a multiple of 4

.Li:
    # ---- C[i][:] *= beta ----
    xorl    %eax, %eax
    jmp     .Ls4c
.Ls4:
    vmulpd  (%rcx,%rax,8), %ymm5, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
.Ls4c:
    cmpq    %rbx, %rax
    jl      .Ls4
    jmp     .Ls1c
.Ls1:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
.Ls1c:
    cmpq    %rsi, %rax
    jl      .Ls1

    # ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
    xorl    %r10d, %r10d             # k
    movq    %r9, %r11                # B row pointer
.Lk:
    vmulsd  (%r8,%r10,8), %xmm0, %xmm3   # t = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm4

    xorl    %eax, %eax
    jmp     .Lj4c
.Lj4:
    vmulpd  (%r11,%rax,8), %ymm4, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
.Lj4c:
    cmpq    %rbx, %rax
    jl      .Lj4
    jmp     .Lj1c
.Lj1:
    vmulsd  (%r11,%rax,8), %xmm3, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
.Lj1c:
    cmpq    %rsi, %rax
    jl      .Lj1

    leaq    (%r11,%rsi,8), %r11      # next B row
    incq    %r10
    cmpq    %rdx, %r10
    jl      .Lk

    leaq    (%rcx,%rsi,8), %rcx      # next C row
    leaq    (%r8,%rdx,8), %r8        # next A row
    decq    %rdi
    jnz     .Li

    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
