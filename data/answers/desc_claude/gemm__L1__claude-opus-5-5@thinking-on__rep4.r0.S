    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
gemm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm1, %ymm3          # ymm3 = beta x4
    movq    %rsi, %r12
    andq    $-4, %r12                  # r12 = nj rounded down to multiple of 4

    xorq    %r10, %r10                 # i = 0
.Li_loop:
    # ---- C[i][:] *= beta ----
    xorq    %rax, %rax
.Lscale_vec:
    cmpq    %r12, %rax
    jae     .Lscale_tail
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %rax
    jae     .Lscale_done
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_tail
.Lscale_done:

    # ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
    movq    %r9, %rbx                  # rbx = &B[0][0]
    xorq    %r11, %r11                 # k = 0
.Lk_loop:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm5 # t = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm6          # ymm6 = t x4

    xorq    %rax, %rax
.Lj_vec:
    cmpq    %r12, %rax
    jae     .Lj_tail
    vmulpd  (%rbx,%rax,8), %ymm6, %ymm7
    vaddpd  (%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jae     .Lj_done
    vmulsd  (%rbx,%rax,8), %xmm5, %xmm7
    vaddsd  (%rcx,%rax,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lj_done:
    leaq    (%rbx,%rsi,8), %rbx        # next row of B
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk_loop

    leaq    (%rcx,%rsi,8), %rcx        # next row of C
    leaq    (%r8,%rdx,8), %r8          # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Li_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
