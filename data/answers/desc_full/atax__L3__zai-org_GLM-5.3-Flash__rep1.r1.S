# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A is m x n row-major: A[i*n + j]. tmp holds intermediate (A*x). y is output.
# GNU as, AT&T syntax, System V x86-64. Uses AVX (no AVX-512). No calls.

    .text
    .globl atax
    .p2align 4
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %rbx          # rbx = m (row counter)
    mov    %rsi, %r12          # r12 = n
    mov    %rdx, %r13          # r13 = A (base, kept for phase 2)
    mov    %rcx, %r14          # r14 = x (base)
    mov    %r8,  %r15          # r15 = y (base)
    mov    %r9,  %rbp          # rbp = tmp (base)
    mov    %r9,  %r8           # r8  = tmp running write pointer

# ------------------------------------------------------------------
# Phase 1: tmp[i] = sum_j A[i*n + j] * x[j]
# ----------------------------------------------------------------#
.Lrow1:
    mov    %r13, %rsi          # rsi = &A[i*n]
    mov    %r14, %rdx          # rdx = x
    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator
    mov    %r12, %rcx          # rcx = remaining count (doubles)

.Lv1:
    cmp    $4, %rcx
    jl     .Lv1t
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add    $32, %rsi
    add    $32, %rdx
    sub    $4, %rcx
    jmp    .Lv1

.Lv1t:
    test   %rcx, %rcx
    je     .Lv1st
.Lv1s:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rsi
    add    $8, %rdx
    dec    %rcx
    jnz    .Lv1s

.Lv1st:
    vmovsd %xmm0, (%r8)        # tmp[i] = row dot x
    add    %r12, %rsi          # rsi = &A[(i+1)*n] (kept in sync)
    add    $8, %r8
    dec    %rbx
    jnz    .Lrow1

# ------------------------------------------------------------------
# Zero y (n doubles)
# ----------------------------------------------------------------#
    mov    %r12, %rcx
    vxorps %ymm0, %ymm0, %ymm0
    mov    %r15, %rdx
.Lz:
    cmp    $4, %rcx
    jl     .Lzt
    vmovupd %ymm0, (%rdx)
    add    $32, %rdx
    sub    $4, %rcx
    jmp    .Lz
.Lzt:
    test   %rcx, %rcx
    je     .Lzdone
.Lzs:
    vmovsd %xmm0, (%rdx)
    add    $8, %rdx
    dec    %rcx
    jnz    .Lzs
.Lzdone:

# ------------------------------------------------------------------
# Phase 2: y[j] += A[i*n + j] * tmp[i]  for each row i (row-major friendly)
# ----------------------------------------------------------------#
    mov    %r13, %rsi          # rsi = A base (restart rows from the beginning)
    mov    %rbp, %rdi          # rdi = running pointer into tmp
.Lrow2:
    vbroadcastsd (%rdi), %ymm3  # ymm3 = broadcast tmp[i]
    mov    %r15, %rdx          # rdx = y (reset per row)
    mov    %rsi, %r10          # r10 = &A[i*n]
    mov    %r12, %rcx

.Lv2:
    cmp    $4, %rcx
    jl     .Lv2t
    vmovupd (%r10), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add    $32, %r10
    add    $32, %rdx
    sub    $4, %rcx
    jmp    .Lv2

.Lv2t:
    test   %rcx, %rcx
    je     .Lv2st
.Lv2s:
    vmovsd (%r10), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add    $8, %r10
    add    $8, %rdx
    dec    %rcx
    jnz    .Lv2s

.Lv2st:
    add    %r12, %rsi          # rsi = &A[(i+1)*n]
    add    $8, %rdi
    dec    %rbx
    jnz    .Lrow2

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
