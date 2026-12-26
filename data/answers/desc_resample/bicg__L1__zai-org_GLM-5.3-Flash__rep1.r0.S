# ----------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp)  = r
#
# Computation:
#   s[j] = 0 for all j
#   for i in 0..n-1:
#       q[i]  = sum_j  A[i*m+j] * p[j]
#       s[j] += r[i] * A[i*m+j]        for all j
#
# GNU assembler, AT&T syntax. Uses AVX/AVX2 only (no AVX-512). No calls.
# ----------------------------------------------------------------------------

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # callee-saved frame: 48 bytes -> stack argument at 56(%rsp)

    movq    %rdi, %rbx              # rbx = m
    movq    %rsi, %r13              # r13 = rows remaining (n)
    movq    %rdx, %r14              # r14 = A row pointer
    movq    %rcx, %r12              # r12 = s base pointer
    movq    %r9,  %rbp              # rbp = p base pointer
    movq    56(%rsp), %r15          # r15 = r pointer (7th argument)

    # ------------------------------------------------------------------
    # s[0..m-1] = 0
    # ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0.0 x4
    movq    %rbx, %rdi
    shrq    $2, %rdi                # block count = m / 4
    movq    %rbx, %rcx
    andq    $3, %rcx                # tail count   = m % 4
    movq    %r12, %r10              # r10 = s pointer

    testq   %rdi, %rdi
    jz      .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %rdi
    jne     .Lz_vec
.Lz_tail:
    testq   %rcx, %rcx
    jz      .Lz_done
.Lz_scl:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rcx
    jne     .Lz_scl
.Lz_done:

    # ------------------------------------------------------------------
    # main row loop (i = 0 .. n-1)
    # ------------------------------------------------------------------
.Lrow:
    movq    %rbp, %r9               # r9  = p current pointer
    movq    %r12, %r10              # r10 = s current pointer

    # load and broadcast r[i]: ymm1 = {r[i],r[i],r[i],r[i]}, xmm1 = r[i]
    vmovsd  (%r15), %xmm1
    vbroadcastsd %xmm1, %ymm1
    addq    $8, %r15

    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = vector part of q accumulator
    vxorpd  %xmm0, %xmm0, %xmm0     # xmm0 = scalar part of q accumulator

    # per-row inner loop counts
    movq    %rbx, %rdi
    shrq    $2, %rdi                # block count = m / 4
    movq    %rbx, %rcx
    andq    $3, %rcx                # tail count  = m % 4

    # ---- vector body: 4 doubles per iteration ----
    testq   %rdi, %rdi
    jz      .Ltl_chk
.Lv_blk:
    vmovupd (%r14), %ymm3           # ymm3 = A[i][j..j+3]
    vmovupd (%r9),  %ymm4           # ymm4 = p[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5     # A*p
    vaddpd  %ymm5, %ymm2, %ymm2     # qacc += A*p
    vmulpd  %ymm3, %ymm1, %ymm4     # r[i]*A
    vmovupd (%r10), %ymm5           # ymm5 = s[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5     # s += r[i]*A
    vmovupd %ymm5, (%r10)
    addq    $32, %r14
    addq    $32, %r9
    addq    $32, %r10
    decq    %rdi
    jne     .Lv_blk

    # ---- scalar tail remainder ----
.Ltl_chk:
    testq   %rcx, %rcx
    jz      .Lq_reduce
.Ltl_scl:
    vmovsd  (%r14), %xmm5           # a  = A[i][j]
    vmovsd  (%r9),  %xmm6           # pj = p[j]
    vmulsd  %xmm6, %xmm5, %xmm6     # a*pj
    vaddsd  %xmm6, %xmm0, %xmm0     # qacc += a*pj
    vmulsd  %xmm1, %xmm5, %xmm6     # r[i]*a
    vaddsd  (%r10), %xmm6, %xmm6    # s[j] + r[i]*a
    vmovsd  %xmm6, (%r10)           # s[j] = s[j] + r[i]*a
    addq    $8, %r14
    addq    $8, %r9
    addq    $8, %r10
    decq    %rcx
    jne     .Ltl_scl

    # ------------------------------------------------------------------
    # q[i] = horizontal sum of ymm2 (+ scalar tail part in xmm0)
    # ------------------------------------------------------------------
.Lq_reduce:
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = {acc2, acc3}
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = {acc0+acc2, acc1+acc3}
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[63:0] = full vector sum
    vaddsd  %xmm0, %xmm2, %xmm2     # add scalar-tail contribution
    vmovsd  %xmm2, (%r8)            # q[i] = result
    addq    $8, %r8

    # advance A row pointer by m doubles (row length)
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r14

    decq    %r13
    jne     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.Lend_bicg:
    .size   bicg, .Lend_bicg - bicg
