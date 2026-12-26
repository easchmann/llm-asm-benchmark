# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C   (row-major, no aliasing, all dims >= 1)
#
# System V args: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#                alpha=xmm0, beta=xmm1

    .text
    .globl gemm
gemm:
    pushq %rbx

    # rbx = nj & -4 : end of the vector (4-wide) part over columns
    movq  %rsi, %rbx
    andq  $-4, %rbx

    # ymm5 = beta broadcast to 4 lanes (kept across all loops)
    vbroadcastsd %xmm1, %ymm5

    # r10 will walk rows of B, r11 is k, rax is the column index j
    # rdi counts remaining rows, rcx = current row of C, r8 = current row of A
    # rdx (nk) and rsi (nj) stay untouched as bounds/strides

.row_loop:
    # ---- C row *= beta : vector part ----
    xorl  %eax, %eax
    testq %rbx, %rbx
    jz    .beta_scalar
.beta_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq  $4, %rax
    cmpq  %rbx, %rax
    jb    .beta_vec
.beta_scalar:
    # ---- C row *= beta : scalar tail (columns rbx .. nj-1) ----
    movq  %rbx, %rax
    cmpq  %rsi, %rax
    jae   .k_init
.beta_scal:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq  %rax
    cmpq  %rsi, %rax
    jb    .beta_scal

.k_init:
    movq  %r9, %r10              # row k of B starts at B
    xorl  %r11d, %r11d           # k = 0
    testq %rdx, %rdx
    jz    .next_row

.k_loop:
    # s = alpha * A[i][k]; broadcast to ymm2
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # ---- C[i][j..j+3] += s * B[k][j..j+3] : vector part ----
    xorl  %eax, %eax
    testq %rbx, %rbx
    jz    .k_scalar
.k_vec:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq  $4, %rax
    cmpq  %rbx, %rax
    jb    .k_vec

.k_scalar:
    # ---- scalar tail: C[i][j] += s * B[k][j] ----
    movq  %rbx, %rax
    cmpq  %rsi, %rax
    jae   .k_next
.k_scal:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq  %rax
    cmpq  %rsi, %rax
    jb    .k_scal

.k_next:
    leaq   (%r10,%rsi,8), %r10   # advance to row k+1 of B
    incq   %r11
    cmpq   %rdx, %r11
    jb     .k_loop

.next_row:
    leaq   (%rcx,%rsi,8), %rcx   # advance to next row of C
    leaq   (%r8,%rdx,8), %r8     # advance to next row of A
    decq   %rdi
    jnz    .row_loop

    popq   %rbx
    vzeroupper
    ret
