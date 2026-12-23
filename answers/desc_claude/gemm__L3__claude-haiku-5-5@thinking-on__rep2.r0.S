# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * B[k][j]
#
# Phase 1 scales C by beta over the flat array (ni*nj elements).
# Phase 2 runs i-k-j loops: for each (i,k) it broadcasts t = alpha*A[i][k]
# and accumulates t*B[k][*] into C[i][*], vectorized 4 doubles at a time
# with AVX (VEX-encoded mul/add, no FMA), with a scalar tail for nj % 4.
#
# Register use (callee-saved registers are preserved):
#   r12 = ni, r13 = nj, r14 = nk, r15 = C, rbx = A, rbp = B
#   r8 = i, r9 = k, r10 = j (or flat index in phase 1)

        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # ni
        movq    %rsi, %r13              # nj
        movq    %rdx, %r14              # nk
        movq    %rcx, %r15              # C
        movq    %r8,  %rbx              # A
        movq    %r9,  %rbp              # B

        # Broadcast beta into ymm1. Low lane (xmm1) still holds beta.
        vbroadcastsd %xmm1, %ymm1

        # ---------- Phase 1: C *= beta over flat array ----------
        movq    %r12, %r11
        imulq   %r13, %r11              # r11 = total = ni*nj
        xorq    %r10, %r10              # p = 0

.Lscale_vec:
        leaq    4(%r10), %rax
        cmpq    %r11, %rax
        ja      .Lscale_tail
        vmovupd (%r15,%r10,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r15,%r10,8)
        addq    $4, %r10
        jmp     .Lscale_vec

.Lscale_tail:
        cmpq    %r11, %r10
        jae     .Lphase2
        vmovsd  (%r15,%r10,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15,%r10,8)
        incq    %r10
        jmp     .Lscale_tail

        # ---------- Phase 2: C += alpha * A * B ----------
.Lphase2:
        # Broadcast alpha into ymm0. Low lane (xmm0) still holds alpha.
        vbroadcastsd %xmm0, %ymm0

        xorq    %r8, %r8                # i = 0
.Li:
        cmpq    %r12, %r8
        jae     .Ldone

        movq    %r8, %rdi
        imulq   %r14, %rdi              # rdi = i*nk  (row offset in A)
        movq    %r8, %rsi
        imulq   %r13, %rsi              # rsi = i*nj  (row offset in C)

        xorq    %r9, %r9                # k = 0
.Lk:
        cmpq    %r14, %r9
        jae     .Lk_end

        leaq    (%rdi,%r9), %rax        # index of A[i][k]
        vmovsd  (%rbx,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     # t = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2       # ymm2 = t in all lanes

        movq    %r9, %rdx
        imulq   %r13, %rdx              # rdx = k*nj  (row offset in B)

        xorq    %r10, %r10              # j = 0
.Lj_vec:
        leaq    4(%r10), %rcx
        cmpq    %r13, %rcx
        ja      .Lj_tail

        leaq    (%rdx,%r10), %rcx       # index of B[k][j]
        vmovupd (%rbp,%rcx,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3     # t * B[k][j..j+3]

        leaq    (%rsi,%r10), %rax       # index of C[i][j]
        vmovupd (%r15,%rax,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rax,8)

        addq    $4, %r10
        jmp     .Lj_vec

.Lj_tail:
        cmpq    %r13, %r10
        jae     .Lk_next
        leaq    (%rdx,%r10), %rcx
        vmovsd  (%rbp,%rcx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        leaq    (%rsi,%r10), %rax
        vmovsd  (%r15,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r15,%rax,8)
        incq    %r10
        jmp     .Lj_tail

.Lk_next:
        incq    %r9
        jmp     .Lk

.Lk_end:
        incq    %r8
        jmp     .Li

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
