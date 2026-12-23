# cholesky.S
# long cholesky(long n, double *A)
#
# In-place Cholesky factorisation of a symmetric matrix stored row-major.
# Only the lower triangle of A is read; it is overwritten with the lower
# triangular factor L such that A = L * L^T.  Entries above the diagonal
# are left unchanged.  Returns 0 on success, or k+1 if the leading
# (k+1)x(k+1) principal block is the first one that is not positive
# definite.
#
# System V AMD64 ABI: n in %rdi, A in %rsi, result in %rax.

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = A
    xorl    %ebx, %ebx              # rbx = k = 0

.Louter:
    cmpq    %r12, %rbx
    jge     .Lsuccess               # k >= n: factorisation complete

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r14     # r14 = &A[k*n]  (row k)

    # ---- diagonal: s = A[k][k] - sum_{j<k} L[k][j]^2 ----
    vmovsd  (%r14,%rbx,8), %xmm0    # s = A[k][k]

    vxorpd  %ymm1, %ymm1, %ymm1     # 4-lane partial sums
    xorl    %ecx, %ecx              # j = 0
    movq    %rbx, %rdx
    andq    $-4, %rdx               # vector limit: k rounded down to multiple of 4
.Ldg_v:
    cmpq    %rdx, %rcx
    jge     .Ldg_vdone
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  (%r14,%rcx,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Ldg_v
.Ldg_vdone:
    vextractf128 $1, %ymm1, %xmm2   # fold the 4 lanes into one scalar
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ldg_s:
    cmpq    %rbx, %rcx              # remaining 0..3 elements
    jge     .Ldg_sdone
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .Ldg_s
.Ldg_sdone:
    vsubsd  %xmm1, %xmm0, %xmm0     # s = A[k][k] - sum

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0           # CF/ZF both clear iff s > 0 (NaN sets both)
    jbe     .Lfail                  # s <= 0 or unordered: not positive definite

    vsqrtsd %xmm0, %xmm0, %xmm0     # xmm0 = d = sqrt(s), kept live for the k step
    vmovsd  %xmm0, (%r14,%rbx,8)    # L[k][k] = d

    # ---- sub-diagonal: L[i][k] = (A[i][k] - sum_{j<k} L[i][j]*L[k][j]) / d ----
    leaq    1(%rbx), %rbp           # i = k+1
.Linner:
    cmpq    %r12, %rbp
    jge     .Lnext_k                # i >= n: column k finished

    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r15     # r15 = &A[i*n]  (row i)

    vmovsd  (%r15,%rbx,8), %xmm3    # t = A[i][k]

    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %ecx, %ecx
    movq    %rbx, %rdx
    andq    $-4, %rdx
.Loff_v:
    cmpq    %rdx, %rcx
    jge     .Loff_vdone
    vmovupd (%r14,%rcx,8), %ymm2          # L[k][j..j+3]
    vmulpd  (%r15,%rcx,8), %ymm2, %ymm2   # * L[i][j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Loff_v
.Loff_vdone:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Loff_s:
    cmpq    %rbx, %rcx
    jge     .Loff_sdone
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  (%r15,%rcx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .Loff_s
.Loff_sdone:
    vsubsd  %xmm1, %xmm3, %xmm3     # t -= dot
    vdivsd  %xmm0, %xmm3, %xmm3     # t /= d
    vmovsd  %xmm3, (%r15,%rbx,8)    # L[i][k] = t

    addq    $1, %rbp
    jmp     .Linner

.Lnext_k:
    addq    $1, %rbx
    jmp     .Louter

.Lfail:
    leaq    1(%rbx), %rax           # return k+1
    vzeroupper
    jmp     .Lret
.Lsuccess:
    xorl    %eax, %eax              # return 0
    vzeroupper
.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
