# cholesky.S — Cholesky factorisation (lower triangle, in place).
# long cholesky(long n, double *A)
#   A is row-major n x n: (i,j) at A[i*n + j]. Only the lower triangle is read.
#   Success: return 0, lower triangle of A holds L with L*L^T = A.
#   Failure: return k+1 for the smallest k whose leading (k+1)x(k+1) block
#   is not positive definite (A may be partly overwritten).

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # r12 = n
        movq    %rsi, %rbx              # rbx = A
        xorl    %r13d, %r13d            # r13 = k = 0

.Lk_loop:
        # r14 = &A[k][0] = A + k*n*8
        movq    %r13, %rax
        imulq   %r12, %rax
        leaq    (%rbx,%rax,8), %r14

        # ---- diagonal: d = A[k][k] - sum_{j<k} A[k][j]^2 ----
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 lanes)
        vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator (vector remainder)
        xorl    %ecx, %ecx              # rcx = j, index into row k
        movq    %r13, %rdx
        andq    $-4, %rdx               # rdx = largest multiple of 4 <= k
.Ldiag_vec:
        cmpq    %rdx, %rcx
        jae     .Ldiag_tail
        vmovupd (%r14,%rcx,8), %ymm1    # A[k][j..j+3]
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Ldiag_vec
.Ldiag_tail:
        cmpq    %r13, %rcx
        jae     .Ldiag_reduce
        vmovsd  (%r14,%rcx,8), %xmm1    # A[k][j]
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        incq    %rcx
        jmp     .Ldiag_tail
.Ldiag_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # sum of vector part
        vaddsd  %xmm3, %xmm0, %xmm0     # total

        vmovsd  (%r14,%r13,8), %xmm2    # A[k][k]
        vsubsd  %xmm0, %xmm2, %xmm2     # d = A[k][k] - sum
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm2            # d ? 0
        jbe     .Lfail                  # d <= 0 (or NaN): not positive definite
        vsqrtsd %xmm2, %xmm2, %xmm2     # L[k][k]
        vmovsd  %xmm2, (%r14,%r13,8)
        vmovapd %xmm2, %xmm15           # xmm15 = L[k][k]

        # ---- rows i = k+1 .. n-1: L[i][k] = (A[i][k] - dot) / L[k][k] ----
        leaq    (%r14,%r12,8), %r15     # r15 = &A[k+1][0]
        movq    %r12, %r10
        subq    %r13, %r10
        decq    %r10                    # r10 = n - k - 1 rows
        jz      .Lnext_k
.Lrow_loop:
        # dot = sum_{j<k} A[i][j] * A[k][j]
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        xorl    %ecx, %ecx              # rcx = j
        movq    %r13, %rdx
        andq    $-4, %rdx
.Ldot_vec:
        cmpq    %rdx, %rcx
        jae     .Ldot_tail
        vmovupd (%r15,%rcx,8), %ymm1    # A[i][j..j+3]
        vmovupd (%r14,%rcx,8), %ymm2    # A[k][j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Ldot_vec
.Ldot_tail:
        cmpq    %r13, %rcx
        jae     .Ldot_reduce
        vmovsd  (%r15,%rcx,8), %xmm1    # A[i][j]
        vmulsd  (%r14,%rcx,8), %xmm1, %xmm1   # * A[k][j]
        vaddsd  %xmm1, %xmm3, %xmm3
        incq    %rcx
        jmp     .Ldot_tail
.Ldot_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0     # total dot
.Ldot_scale:
        vmovsd  (%r15,%r13,8), %xmm2    # A[i][k]
        vsubsd  %xmm0, %xmm2, %xmm2     # - dot
        vdivsd  %xmm15, %xmm2, %xmm2    # / L[k][k]
        vmovsd  %xmm2, (%r15,%r13,8)    # L[i][k]
        leaq    (%r15,%r12,8), %r15     # r15 = &A[i+1][0]
        decq    %r10
        jnz     .Lrow_loop
.Lnext_k:
        incq    %r13
        cmpq    %r12, %r13
        jb      .Lk_loop
        xorl    %eax, %eax              # success -> 0
.Lepi:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
.Lfail:
        leaq    1(%r13), %rax           # return k + 1
        jmp     .Lepi

        .size   cholesky, .-cholesky
