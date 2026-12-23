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
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm1, %ymm1          # ymm1 = beta (x4), xmm1 low = beta
    leaq    (,%rsi,8), %r10            # row stride of C and B in bytes
    leaq    (,%rdx,8), %r11            # row stride of A in bytes
    movq    %rsi, %r14
    andq    $-4, %r14                  # nj rounded down to multiple of 4

    xorq    %rbx, %rbx                 # i = 0
.Li_loop:
    # ---- C[i,:] *= beta ----
    xorq    %rax, %rax
    testq   %r14, %r14
    jz      .Lscale_tail
.Lscale_vec:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %rax
    jae     .Lscale_done
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_tail
.Lscale_done:

    # ---- for k: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    movq    %r9, %r12                  # B row pointer
    xorq    %r13, %r13                 # k = 0
.Lk_loop:
    vmulsd  (%r8,%r13,8), %xmm0, %xmm2 # a = alpha*A[i,k]
    vbroadcastsd %xmm2, %ymm2
    xorq    %rax, %rax
    testq   %r14, %r14
    jz      .Lj_tail
.Lj_vec:
    vmulpd  (%r12,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jae     .Lj_done
    vmulsd  (%r12,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lj_done:
    addq    %r10, %r12                 # next row of B
    incq    %r13
    cmpq    %rdx, %r13
    jb      .Lk_loop

    addq    %r10, %rcx                 # next row of C
    addq    %r11, %r8                  # next row of A
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
