#include <stddef.h>

# ============================================================================
# void trmv(long n, const double *L, const double *x, double *y)
# ============================================================================
# Lower-triangular matrix–vector multiply:
#   y[i] = sum_{j=0..i} L[i*n + j] * x[j]     for i = 0 .. n-1
#
# Calling convention (System V AMD64 ABI):
#   RDI = n          (long)
#   RSI = L          (const double *)
#   RDX = x          (const double *)
#   RCX = y          (double *)
#
# Implementation:
#   Outer loop is vectorised with AVX2 (4 doubles / YMM).  For each block of
#   four rows we walk the columns j = 0 .. i, keeping four running dot-products
#   in YMM registers.  Remainder rows are handled by a scalar epilogue.
# ============================================================================

.section .text
.align 32
.globl trmv
.type  trmv,@function

trmv:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will clobber
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp            # rbp = n
    movq    %rsi, %r12            # r12 = L (base)
    movq    %rdx, %r13            # r13 = x (base)
    movq    %rcx, %r14            # r14 = y (base)

    testq   %rbp, %rbp
    jle     .Ldone                # n <= 0 (should not happen per spec)

    # ------------------------------------------------------------
    # Vectorised outer loop: process 4 rows at a time
    # ------------------------------------------------------------
    xorq    %r15, %r15            # r15 = i  (current row block base)

.Louter_vec:
    leaq    4(%r15), %rax         # rax = i + 4
    cmpq    %rbp, %rax
    jg      .Louter_scalar        # not enough rows left for a full 4-row block

    # ----- initialise 4 accumulators to zero -----
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = sum for row i+0
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = sum for row i+1
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = sum for row i+2
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = sum for row i+3

    # ----- pre-compute row-base pointers for the 4 rows -----
    leaq    (,%r15,8), %rax               # rax = i * 8
    leaq    (%r12,%rax,1), %r8            # r8  = L + i*n*8  (row i)
    leaq    8(%rax), %rbx                 # rbx = (i+1)*8
    leaq    (%r12,%rbx,1), %r9            # r9  = L + (i+1)*n*8
    leaq    16(%rax), %rcx                # rcx = (i+2)*8
    leaq    (%r12,%rcx,1), %r10           # r10 = L + (i+2)*n*8
    leaq    24(%rax), %rdx                # rdx = (i+3)*8
    leaq    (%r12,%rdx,1), %r11           # r11 = L + (i+3)*n*8

    xorq    %rax, %rax                    # rax = j (column index)

.Linner_vec:
    # loop condition: j <= i+3
    cmpq    %r15, %rax
    jg      .Lstore_vec4

    # load x[j] once and broadcast to 4 lanes
    vmovsd  (%r13,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # row i+0
    vmovupd (%r8,%rax,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0

    # row i+1
    vmovupd (%r9,%rax,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1

    # row i+2
    vmovupd (%r10,%rax,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2

    # row i+3
    vmovupd (%r11,%rax,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    $1, %rax
    jmp     .Linner_vec

.Lstore_vec4:
    # horizontal reduction of each ymm accumulator -> scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, (%r14,%r15,8)

    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd  %xmm1, 8(%r14,%r15,8)

    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd  %xmm2, 16(%r14,%r15,8)

    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vmovsd  %xmm3, 24(%r14,%r15,8)

    addq    $4, %r15
    jmp     .Louter_vec

# ------------------------------------------------------------
# Scalar epilogue for remaining 0-3 rows
# ------------------------------------------------------------
.Louter_scalar:
    cmpq    %rbp, %r15
    jge     .Ldone

.Lscalar_row:
    # compute y[i] for single row i = r15
    vxorpd  %xmm0, %xmm0, %xmm0           # sum = 0
    xorq    %rax, %rax                    # j = 0

.Lscalar_inner:
    cmpq    %r15, %rax
    jg      .Lscalar_store

    vmovsd  (%r13,%rax,8), %xmm1          # x[j]
    leaq    (%r12,%r15,8), %rbx
    imulq   %rbp, %rbx                    # rbx = i * n * 8
    vmovsd  (%r12,%rbx,%rax,8), %xmm2     # L[i*n + j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Lscalar_inner

.Lscalar_store:
    vmovsd  %xmm0, (%r14,%r15,8)
    addq    $1, %r15
    cmpq    %rbp, %r15
    jl      .Lscalar_row

.Ldone:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
