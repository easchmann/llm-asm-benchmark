    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx                 # rbx = nj rounded down to multiple of 4
    vbroadcastsd %xmm1, %ymm1         # ymm1 = beta x4 (xmm1 low still beta)

.Li_loop:
    # ---- C[i,:] *= beta ----
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lscale_tail
.Lscale4:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lscale4
.Lscale_tail:
    cmpq    %rsi, %rax
    jge     .Lk_start
.Lscale1:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscale1

.Lk_start:
    movq    %r9, %r10                 # r10 = &B[k*nj]
    xorl    %r11d, %r11d              # k = 0
.Lk_loop:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm3   # t = alpha * A[i*nk+k]
    vbroadcastsd %xmm3, %ymm3
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lj_tail
.Lj4:
    vmulpd  (%r10,%rax,8), %ymm3, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lj4
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lk_next
.Lj1:
    vmulsd  (%r10,%rax,8), %xmm3, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lj1
.Lk_next:
    leaq    (%r10,%rsi,8), %r10       # next row of B
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

    leaq    (%rcx,%rsi,8), %rcx       # next row of C
    leaq    (%r8,%rdx,8), %r8         # next row of A
    decq    %rdi
    jnz     .Li_loop

    popq    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
