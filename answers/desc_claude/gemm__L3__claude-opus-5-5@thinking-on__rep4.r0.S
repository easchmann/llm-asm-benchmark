# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
# Computes C = beta*C + alpha*(A*B), all row-major.

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm0          # alpha in all lanes (low lane = alpha)
    vbroadcastsd %xmm1, %ymm1          # beta in all lanes

    leaq    (,%rsi,8), %rbx            # row stride of B and C in bytes (nj*8)
    leaq    -4(%rsi), %rax             # vector loop limit: j <= nj-4
    movq    %r8, %r12                  # r12 = pointer to row i of A
    xorq    %r10, %r10                 # i = 0

.Li_loop:
    # Scale row i of C by beta
    xorq    %r13, %r13                 # j = 0
.Lscale_vec:
    cmpq    %rax, %r13
    jg      .Lscale_tail
    vmulpd  (%rcx,%r13,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%r13,8)
    addq    $4, %r13
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %r13
    jge     .Lscale_done
    vmulsd  (%rcx,%r13,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%r13,8)
    incq    %r13
    jmp     .Lscale_tail
.Lscale_done:

    # Accumulate alpha * A[i][k] * B[k][*] into row i of C
    xorq    %r14, %r14                 # k = 0
    movq    %r9, %r15                  # r15 = pointer to row k of B
.Lk_loop:
    vmulsd  (%r12,%r14,8), %xmm0, %xmm2    # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    xorq    %r13, %r13                 # j = 0
.Lacc_vec:
    cmpq    %rax, %r13
    jg      .Lacc_tail
    vmulpd  (%r15,%r13,8), %ymm2, %ymm3
    vaddpd  (%rcx,%r13,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r13,8)
    addq    $4, %r13
    jmp     .Lacc_vec
.Lacc_tail:
    cmpq    %rsi, %r13
    jge     .Lacc_done
    vmulsd  (%r15,%r13,8), %xmm2, %xmm3
    vaddsd  (%rcx,%r13,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r13,8)
    incq    %r13
    jmp     .Lacc_tail
.Lacc_done:
    addq    %rbx, %r15                 # next row of B
    incq    %r14
    cmpq    %rdx, %r14
    jl      .Lk_loop

    # Advance to the next row of C and A
    addq    %rbx, %rcx
    leaq    (%r12,%rdx,8), %r12
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
