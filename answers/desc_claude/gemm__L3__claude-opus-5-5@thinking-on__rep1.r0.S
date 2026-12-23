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

    vbroadcastsd %xmm1, %ymm1          # beta in all lanes
    leaq    (,%rsi,8), %r14            # row stride of B and C in bytes
    movq    %rsi, %rbx
    andq    $-4, %rbx                  # nj rounded down to multiple of 4

.Li_loop:
    # ---- scale row i of C by beta ----
    xorl    %eax, %eax
.Lscale4:
    cmpq    %rbx, %rax
    jae     .Lscale1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale4
.Lscale1:
    cmpq    %rsi, %rax
    jae     .Lk_init
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale1

.Lk_init:
    xorl    %r12d, %r12d               # k = 0
    movq    %r9, %r13                  # B row pointer
.Lk_loop:
    vmulsd  (%r8,%r12,8), %xmm0, %xmm2 # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax
.Lj4:
    cmpq    %rbx, %rax
    jae     .Lj1
    vmulpd  (%r13,%rax,8), %ymm2, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %rax
    jae     .Lk_next
    vmulsd  (%r13,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lj1

.Lk_next:
    addq    %r14, %r13                 # next row of B
    incq    %r12
    cmpq    %rdx, %r12
    jb      .Lk_loop

    addq    %r14, %rcx                 # next row of C
    leaq    (%r8,%rdx,8), %r8          # next row of A
    decq    %rdi
    jnz     .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
