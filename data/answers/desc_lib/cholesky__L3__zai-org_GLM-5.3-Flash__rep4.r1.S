# cholesky.S — Cholesky factorisation (lower triangle, in place), GNU as, AT&T syntax.
# long cholesky(long n, double *A)
#   A row-major n x n, (i,j) at A[i*n + j]. Returns 0 on success,
#   or k+1 for the smallest k whose leading (k+1)x(k+1) block is not PD.

        .text
        .p2align 4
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
        movq    %rsi, %rbx              # rbx = A
        xorl    %ebp, %ebp              # rbp = k = 0

.Lk_loop:
        # r13 = row k base = A + k*n*8
        movq    %rbp, %rax
        imulq   %r12, %rax
        leaq    (%rbx,%rax,8), %r13

        # ---- diagonal step: d = A[k][k] - sum_{j<k} A[k][j]^2 ----
        vxorpd  %xmm0, %xmm0, %xmm0     # acc (upper ymm lanes zeroed by VEX)
        movq    %rbp, %rcx              # count = k
        testq   %rcx, %rcx
        jz      .Ldiag_sub
        movq    %r13, %rax              # pointer into row k
        movq    %rcx, %rdx
        shrq    $2, %rdx                # 4-wide blocks
        jz      .Ldiag_tail
.Ldiag_vec:
        vmovupd (%rax), %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rax
        decq    %rdx
        jnz     .Ldiag_vec
.Ldiag_tail:
        movq    %rcx, %rdx
        andl    $3, %edx                # remainder
        jz      .Ldiag_reduce
.Ldiag_tloop:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        decq    %rdx
        jnz     .Ldiag_tloop
.Ldiag_reduce:                          # horizontal sum of ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldiag_sub:
        vmovsd  (%r13,%rbp,8), %xmm2    # A[k][k]
        vsubsd  %xmm0, %xmm2, %xmm0     # d = A[k][k] - sum
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0            # d <= 0 (or NaN) -> not PD
        jbe     .Lfail
        vsqrtsd %xmm0, %xmm0, %xmm0     # L[k][k]
        vmovsd  %xmm0, (%r13,%rbp,8)
        vmovapd %xmm0, %xmm15           # xmm15 = L[k][k]

        # ---- update rows i = k+1 .. n-1 ----
        leaq    (%r13,%r12,8), %r14     # r14 = row k+1 base
        movq    %r12, %r10
        subq    %rbp, %r10
        decq    %r10                    # r10 = n - k - 1 rows to do
        jz      .Lnext_k
.Lrow_loop:
        movq    %r13, %r15              # r15 = pointer into row k
        vxorpd  %xmm0, %xmm0, %xmm0     # acc A
        vxorpd  %xmm5, %xmm5, %xmm5     # acc B
        movq    %rbp, %rcx              # count = k
        testq   %rcx, %rcx
        jz      .Ldot_scale
        movq    %rcx, %rdx
        shrq    $3, %rdx                # blocks of 8 (two 4-wide chains)
        jz      .Ldot_mid
.Ldot_vec:
        vmovupd (%r14), %ymm1
        vmovupd (%r15), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%r14), %ymm1
        vmovupd 32(%r15), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $64, %r14
        addq    $64, %r15
        decq    %rdx
        jnz     .Ldot_vec
.Ldot_mid:
        movq    %rcx, %rdx
        shrq    $2, %rdx
        andl    $1, %edx                # one leftover 4-block (when k%8 >= 4)
        jz      .Ldot_tail
        vmovupd (%r14), %ymm1
        vmovupd (%r15), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %r14
        addq    $32, %r15
.Ldot_tail:
        movq    %rcx, %rdx
        andl    $3, %edx                # scalar remainder
        jz      .Ldot_reduce
.Ldot_tloop:
        vmovsd  (%r14), %xmm1
        vmulsd  (%r15), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r14
        addq    $8, %r15
        decq    %rdx
        jnz     .Ldot_tloop
.Ldot_reduce:                           # total = sum(xmm0 lanes) + sum(ymm5 lanes)
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vextractf128 $1, %ymm5, %xmm3
        vaddpd  %xmm3, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_scale:                            # after the loops r14 points at A[i][k]
        vmovsd  (%r14), %xmm2           # A[i][k]
        vsubsd  %xmm0, %xmm2, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)           # store L[i][k]
        # advance r14 to next row base: r14 += (n - k)*8
        leaq    (%r14,%r12,8), %r14
        movq    %rbp, %rax
        shlq    $3, %rax
        subq    %rax, %r14
        decq    %r10
        jnz     .Lrow_loop
.Lnext_k:
        incq    %rbp
        cmpq    %r12, %rbp
        jb      .Lk_loop
        xorl    %eax, %eax              # success -> 0

.Lepi:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
.Lfail:
        leaq    1(%rbp), %rax           # return k + 1
        jmp     .Lepi

        .size   cholesky, .-cholesky
