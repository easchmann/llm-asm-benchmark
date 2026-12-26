# mm3: G = (A*B) * (C*D)
# System V AMD64 ABI:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack: A, B, F, C, D, G
# Steps:
#   E = A*B   (ni x nj), inner dimension nk
#   F = C*D   (nj x nl), inner dimension nm
#   G = E*F   (ni x nl), inner dimension nj
# Uses AVX (no FMA), with a scalar tail for leftover columns.

        .text

# MATMUL n, m, k, P, Q, X  computes X(n x m) = P(n x k) * Q(k x m)
.macro MATMUL n, m, k, P, Q, X
        movq    \n, %r8                 # n
        movq    \m, %r9                 # m
        movq    \k, %r10                # k
        movq    \P, %r11                # current row of P
        movq    \Q, %r12                # Q base
        movq    \X, %r13                # current row of X
        movq    %r9, %r14
        shlq    $3, %r14                # row stride of Q and X, in bytes
        movq    %r10, %r15
        shlq    $3, %r15                # row stride of P, in bytes
        movq    %r9, %rbx
        andq    $-4, %rbx               # m rounded down to a multiple of 4
        xorq    %rcx, %rcx              # i = 0
.Li\@:
        # zero the row X[i,:]
        xorq    %rax, %rax
.Lz\@:
        cmpq    %r9, %rax
        jge     .Lzd\@
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz\@
.Lzd\@:
        xorq    %rdx, %rdx              # kk = 0
        movq    %r12, %rsi              # rsi = row kk of Q
.Lk\@:
        vbroadcastsd (%r11,%rdx,8), %ymm0
        xorq    %rax, %rax              # j = 0
.Lj\@:
        cmpq    %rbx, %rax
        jge     .Lt\@
        vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
        vaddpd  (%r13,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lj\@
.Lt\@:
        cmpq    %r9, %rax
        jge     .Lkn\@
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
        vaddsd  (%r13,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     .Lt\@
.Lkn\@:
        addq    %r14, %rsi
        incq    %rdx
        cmpq    %r10, %rdx
        jl      .Lk\@
        addq    %r15, %r11
        addq    %r14, %r13
        incq    %rcx
        cmpq    %r8, %rcx
        jl      .Li\@
.endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp
        # locals
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8, 32(%rsp)           # nm
        movq    %r9, 40(%rsp)           # E
        # stack args: A=120, B=128, F=136, C=144, D=152, G=160 (relative to rsp)

        # E = A * B   (ni x nj, inner dimension nk)
        MATMUL  0(%rsp), 8(%rsp), 16(%rsp), 120(%rsp), 128(%rsp), 40(%rsp)
        # F = C * D   (nj x nl, inner dimension nm)
        MATMUL  8(%rsp), 24(%rsp), 32(%rsp), 144(%rsp), 152(%rsp), 136(%rsp)
        # G = E * F   (ni x nl, inner dimension nj)
        MATMUL  0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 136(%rsp), 160(%rsp)

        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
