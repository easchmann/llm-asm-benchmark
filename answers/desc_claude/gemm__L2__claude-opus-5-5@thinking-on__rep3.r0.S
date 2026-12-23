# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    leaq    (,%rsi,8), %r12         # row stride of C and B in bytes
    movq    %rsi, %r13
    andq    $-4, %r13               # nj rounded down to multiple of 4
    vbroadcastsd %xmm1, %ymm5       # beta broadcast

    xorq    %r10, %r10              # i = 0
.Li_loop:
    # ---- C[i][:] *= beta ----
    xorq    %rax, %rax
.Lb_vec:
    cmpq    %r13, %rax
    jge     .Lb_tail
    vmulpd  (%rcx,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lb_vec
.Lb_tail:
    cmpq    %rsi, %rax
    jge     .Lb_done
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lb_tail
.Lb_done:

    # ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
    movq    %r9, %rbx               # B row pointer
    xorq    %r11, %r11              # k = 0
.Lk_loop:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2   # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax
.Lj_vec:
    cmpq    %r13, %rax
    jge     .Lj_tail
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lj_done:
    addq    %r12, %rbx              # next row of B
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

    leaq    (%r8,%rdx,8), %r8       # next row of A
    addq    %r12, %rcx              # next row of C
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Li_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
