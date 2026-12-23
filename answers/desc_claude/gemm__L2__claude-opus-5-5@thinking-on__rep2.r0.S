    .text
    .globl gemm
    .type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm1, %ymm1          # beta in all lanes
    leaq    (,%rsi,8), %r10            # row stride (bytes) for B and C
    movq    %rsi, %r11
    andq    $-4, %r11                  # nj rounded down to multiple of 4
    movq    %r8, %r13                  # pointer into A (walks contiguously)
    movq    %rdi, %r12                 # i counter

.Li:
    # ---- C[i,:] *= beta ----
    xorl    %eax, %eax
.Lsv:
    cmpq    %r11, %rax
    jae     .Lst
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lsv
.Lst:
    cmpq    %rsi, %rax
    jae     .Lsd
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst
.Lsd:
    # ---- for k: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    movq    %r9, %r15                  # B row pointer
    movq    %rdx, %r14                 # k counter
.Lk:
    vmulsd  (%r13), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
.Ljv:
    cmpq    %r11, %rax
    jae     .Ljt
    vmulpd  (%r15,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ljv
.Ljt:
    cmpq    %rsi, %rax
    jae     .Ljd
    vmulsd  (%r15,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljd:
    addq    $8, %r13
    addq    %r10, %r15
    decq    %r14
    jnz     .Lk

    addq    %r10, %rcx                 # next row of C
    decq    %r12
    jnz     .Li

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
