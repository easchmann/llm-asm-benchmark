    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm1, %ymm3          # beta vector
    leaq    0(,%rsi,8), %r10            # row stride of C/B in bytes
    leaq    0(,%rdx,8), %r11            # row stride of A in bytes
    movq    %rsi, %r13
    andq    $-4, %r13                   # nj rounded down to multiple of 4

.Li_loop:
    # ---- C[i][:] *= beta ----
    xorq    %rax, %rax
    cmpq    %r13, %rax
    jge     .Lbeta_tail
.Lbeta_vec:
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lbeta_vec
.Lbeta_tail:
    cmpq    %rsi, %rax
    jge     .Lbeta_done
.Lbeta_scalar:
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lbeta_scalar
.Lbeta_done:

    # ---- k loop ----
    xorq    %rbx, %rbx                  # k
    movq    %r9, %r12                   # B row pointer
.Lk_loop:
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm5  # alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm6

    xorq    %rax, %rax
    cmpq    %r13, %rax
    jge     .Lj_tail
.Lj_vec:
    vmulpd  (%r12,%rax,8), %ymm6, %ymm7
    vaddpd  (%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
.Lj_scalar:
    vmulsd  (%r12,%rax,8), %xmm5, %xmm7
    vaddsd  (%rcx,%rax,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lj_scalar
.Lj_done:
    addq    %r10, %r12
    incq    %rbx
    cmpq    %rdx, %rbx
    jl      .Lk_loop

    addq    %r10, %rcx                  # next row of C
    addq    %r11, %r8                   # next row of A
    decq    %rdi
    jnz     .Li_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
