# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (System V):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm1, %ymm1           # ymm1 = beta in all 4 lanes
    movq    %rsi, %r12
    andq    $-4, %r12                   # r12 = nj rounded down to a multiple of 4
    leaq    (,%rsi,8), %r13             # r13 = row stride of B and C in bytes

.Li_loop:
    # Scale this row of C by beta.
    xorl    %eax, %eax
    cmpq    %r12, %rax
    jge     .Ls_tail
.Ls_vec:
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Ls_vec
.Ls_tail:
    cmpq    %rsi, %rax
    jge     .Ls_done
.Ls_scalar:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ls_scalar
.Ls_done:

    movq    %r9, %rbx                   # rbx = current row of B
    movq    %rdx, %r10                  # r10 = k counter

.Lk_loop:
    vmulsd  (%r8), %xmm0, %xmm3         # t = alpha * A[i*nk + k]
    vbroadcastsd %xmm3, %ymm3
    addq    $8, %r8                     # A is read sequentially across i and k

    xorl    %eax, %eax
    cmpq    %r12, %rax
    jge     .Lj_tail
.Lj_vec:
    vmulpd  (%rbx,%rax,8), %ymm3, %ymm2 # t * B[k][j]
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2 # C[i][j] + t*B[k][j]
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lj_done
.Lj_scalar:
    vmulsd  (%rbx,%rax,8), %xmm3, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lj_scalar
.Lj_done:
    addq    %r13, %rbx                  # next row of B
    decq    %r10
    jnz     .Lk_loop

    addq    %r13, %rcx                  # next row of C
    decq    %rdi
    jnz     .Li_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
