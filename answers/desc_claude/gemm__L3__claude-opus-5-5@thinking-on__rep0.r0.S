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

    vbroadcastsd %xmm1, %ymm1          # beta broadcast
    movq    %rsi, %r14
    andq    $-4, %r14                  # nj rounded down to multiple of 4
    leaq    (,%rsi,8), %r11            # nj*8 bytes (row stride of B and C)
    leaq    (,%rdx,8), %rbx            # nk*8 bytes (row stride of A)
    xorq    %r10, %r10                 # i = 0

.Lrow:
    # ---- scale row of C by beta ----
    xorq    %rax, %rax
    cmpq    %r14, %rax
    jge     .Lscale_tail
.Lscale_vec:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jl      .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %rax
    jge     .Lscale_done
.Lscale_s:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscale_s
.Lscale_done:

    # ---- accumulate alpha*A[i][k]*B[k][:] ----
    xorq    %r12, %r12                 # k = 0
    movq    %r9, %r13                  # B row pointer
.Lk:
    vmulsd  (%r8,%r12,8), %xmm0, %xmm3 # a = alpha*A[i][k]
    vbroadcastsd %xmm3, %ymm4
    xorq    %rax, %rax
    cmpq    %r14, %rax
    jge     .Lj_tail
.Lj_vec:
    vmulpd  (%r13,%rax,8), %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jl      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
.Lj_s:
    vmulsd  (%r13,%rax,8), %xmm3, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lj_s
.Lj_done:
    addq    %r11, %r13                 # next row of B
    incq    %r12
    cmpq    %rdx, %r12
    jl      .Lk

    addq    %r11, %rcx                 # next row of C
    addq    %rbx, %r8                  # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
