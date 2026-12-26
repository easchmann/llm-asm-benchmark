    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    pushq   %rbx
    vbroadcastsd %xmm0, %ymm2          # alpha in all lanes
    vbroadcastsd %xmm1, %ymm3          # beta in all lanes
    movq    %rsi, %rbx
    andq    $-4, %rbx                  # nj rounded down to multiple of 4

.Li:
    # ---- C[i,:] *= beta ----
    xorq    %r10, %r10
.Lb4:
    cmpq    %rbx, %r10
    jae     .Lb1
    vmulpd  (%rcx,%r10,8), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lb4
.Lb1:
    cmpq    %rsi, %r10
    jae     .Lbd
    vmulsd  (%rcx,%r10,8), %xmm3, %xmm4
    vmovsd  %xmm4, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lb1
.Lbd:
    # ---- C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    movq    %r9, %rax                  # B row pointer
    movq    %rdx, %r11                 # k counter
.Lk:
    vmulsd  (%r8), %xmm2, %xmm5        # alpha * A[i,k]
    vbroadcastsd %xmm5, %ymm5
    addq    $8, %r8
    xorq    %r10, %r10
.Lj4:
    cmpq    %rbx, %r10
    jae     .Lj1
    vmulpd  (%rax,%r10,8), %ymm5, %ymm6
    vaddpd  (%rcx,%r10,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %r10
    jae     .Ljd
    vmulsd  (%rax,%r10,8), %xmm5, %xmm6
    vaddsd  (%rcx,%r10,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lj1
.Ljd:
    leaq    (%rax,%rsi,8), %rax        # next B row
    decq    %r11
    jnz     .Lk

    leaq    (%rcx,%rsi,8), %rcx        # next C row (A already advanced by nk)
    decq    %rdi
    jnz     .Li

    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
