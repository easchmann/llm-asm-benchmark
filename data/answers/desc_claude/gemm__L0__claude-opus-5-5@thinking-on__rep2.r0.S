# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx                   # rbx = nj rounded down to multiple of 4

    vbroadcastsd %xmm1, %ymm1           # ymm1 = beta (all lanes, low lane too)

.Li:
    # ---- C[i,:] *= beta ----
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jae     .Lscale_tail
.Lscale_vec:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %rax
    jae     .Lscale_done
.Lscale_s:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lscale_s
.Lscale_done:

    # ---- for k: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    movq    %r9, %r10                   # r10 = B row pointer
    xorl    %r11d, %r11d                # k = 0
.Lk:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2  # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jae     .Lj_tail
.Lj_vec:
    vmulpd  (%r10,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jae     .Lj_done
.Lj_s:
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lj_s
.Lj_done:
    leaq    (%r10,%rsi,8), %r10         # next B row
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk

    leaq    (%rcx,%rsi,8), %rcx         # next C row
    leaq    (%r8,%rdx,8), %r8           # next A row
    decq    %rdi
    jnz     .Li

    popq    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
