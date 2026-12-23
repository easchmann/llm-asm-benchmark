# ------------------------------------------------------------------
# atax:  y = A^T * (A * x)              x86-64, System V ABI, GNU as
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
#   rdi = m    rsi = n    rdx = A
#   rcx = x    r8  = y    r9  = tmp
#
# A is m x n stored row-major (element (i,j) = A[i*n+j]);
# x has n elements, y has n elements, tmp has m elements.
#
# Phase 1 : tmp[i] = sum_j A[i*n+j] * x[j]      for i = 0..m-1
# Phase 2 : y[j]   = sum_i A[i*n+j] * tmp[i]    for j = 0..n-1
#           (done as: y[j] = 0; then y += tmp[i] * A[i][:])
#
# Vectorisation: 4 doubles per ymm register (AVX / AVX2, no AVX-512).
# All memory accesses use unaligned forms so no alignment is required,
# and no access ever runs past the end of an array.
# ------------------------------------------------------------------

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %r12
        pushq   %r13
        movq    %rdx, %r12              # r12 = A base
        movq    %rcx, %r13              # r13 = x base

        # ================= phase 1 : tmp[i] = A[i][:] . x =================
        xorl    %r10d, %r10d            # i = 0
        .p2align 4
.Lrow:
        cmpq    %rdi, %r10
        jge     .Lphase2

        movq    %r10, %rax
        imulq   %rsi, %rax              # i*n
        leaq    (%r12,%rax,8), %rdx     # rdx = &A[i*n]
        movq    %r13, %rcx              # rcx = &x[0]

        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator block 0
        vxorpd  %ymm4, %ymm4, %ymm4     # accumulator block 1
        vxorpd  %xmm6, %xmm6, %xmm6     # scalar tail accumulator

        movq    %rsi, %rax              # remaining = n
        .p2align 4
.Lrow8:                                 # 8 elements per iteration
        cmpq    $8, %rax
        jb      .Lrow4
        vmovupd 0(%rdx),  %ymm1
        vmovupd 32(%rdx), %ymm2
        vmovupd 0(%rcx),  %ymm3
        vmovupd 32(%rcx), %ymm5
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %rax
        jmp     .Lrow8
        .p2align 4
.Lrow4:                                 # 4 elements per iteration
        cmpq    $4, %rax
        jb      .Lrow1
        vmovupd (%rdx), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rax
.Lrow1:                                 # 0..3 remaining elements
        testq   %rax, %rax
        jz      .Lreduce
        vmovsd  (%rdx), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm6, %xmm6
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rax
        jmp     .Lrow1
.Lreduce:                               # horizontal sum -> tmp[i]
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm6, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%r10,8)     # tmp[i] = ...
        incq    %r10
        jmp     .Lrow

        # ================= phase 2 : y = A^T * tmp =======================
.Lphase2:
        # ---- y[0:n) = 0.0 ----
        movq    %r8, %rdx               # rdx = &y[0]
        movq    %rsi, %rax              # remaining = n
        vxorpd  %ymm0, %ymm0, %ymm0
        .p2align 4
.Lzero4:
        cmpq    $4, %rax
        jb      .Lzero1
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        testq   %rax, %rax
        jz      .Lacc_begin
        vmovsd  %xmm0, (%rdx)           # store exactly 8 zero bytes
        addq    $8, %rdx
        decq    %rax
        jmp     .Lzero1

        # ---- y += tmp[i] * A[i][:]  for i = 0..m-1 ----
.Lacc_begin:
        xorl    %r10d, %r10d            # i = 0
        .p2align 4
.Lacc:
        cmpq    %rdi, %r10
        jge     .Ldone

        movq    %r10, %rax
        imulq   %rsi, %rax              # i*n
        leaq    (%r12,%rax,8), %rdx     # rdx = &A[i*n]
        vbroadcastsd (%r9,%r10,8), %ymm2   # ymm2 = tmp[i]
        movq    %r8, %rcx               # rcx = &y[0]
        movq    %rsi, %rax              # remaining = n
        .p2align 4
.Lacc4:
        cmpq    $4, %rax
        jb      .Lacc1
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  (%rcx), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rax
        jmp     .Lacc4
.Lacc1:
        testq   %rax, %rax
        jz      .Lacc_next
        vmovsd  (%rdx), %xmm0
        vmulsd  (%r9,%r10,8), %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rax
        jmp     .Lacc1
.Lacc_next:
        incq    %r10
        jmp     .Lacc

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        ret
        .size   atax, .-atax

        .section        .note.GNU-stack,"",@progbits
