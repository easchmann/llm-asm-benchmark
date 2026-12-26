# mm3.S — G = (A*B) * (C*D) via E = A*B, F = C*D
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit). No calls, no AVX-512.

        .text
        .globl  mm3
        .type   mm3, @function

# Stack frame slot offsets (local copies of parameters/pointers)
        .set    s_ni, 0
        .set    s_nj, 8
        .set    s_nk, 16
        .set    s_nl, 24
        .set    s_nm, 32
        .set    s_E,  40
        .set    s_A,  48
        .set    s_B,  56
        .set    s_F,  64
        .set    s_C,  72
        .set    s_D,  80
        .set    s_G,  88

# ---------------------------------------------------------------------
# Macro: generate a matrix multiply
#   dst[M x N] = Lp[M x K] * Rp[K x N]
# where row strides (in elements) are: dst: N, Lp: K, Rp: N.
#
# Register conventions inside macro:
#   r15 = rows remaining (M), r14 = dst row ptr, r13 = Lp row ptr
#   r12 = columns remaining (N), rsi = Rp/dst row stride in bytes
#   rdi = k counter, rbx/rbp/r10/r11 = Rp pointers, rax/rcx/rdx/r8 scratch
#   ymm0 = broadcast Lp element, ymm1-4 accumulators, ymm5-8 products
# ---------------------------------------------------------------------
        .macro  MATMUL P, MS, KS, NS, DS, LS, RS
\P\()_row:
        movq    \DS(%rsp), %r14
        movq    \LS(%rsp), %r13
        movq    \MS(%rsp), %r15
        movq    \NS(%rsp), %rsi
        shlq    $3, %rsi
\P\()_rowloop:
        movq    \NS(%rsp), %r12
\P\()_v16:
        cmpq    $16, %r12
        jb      \P\()_v4
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    \NS(%rsp), %rax
        subq    %r12, %rax
        shlq    $3, %rax
        movq    \RS(%rsp), %rbx
        addq    %rax, %rbx
        leaq    32(%rbx), %rbp
        leaq    64(%rbx), %r10
        leaq    96(%rbx), %r11
        movq    \KS(%rsp), %rdi
\P\()_k16:
        vbroadcastsd    -8(%r13,%rdi,8), %ymm0
        vmulpd  (%rbx), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  (%rbp), %ymm0, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  (%r10), %ymm0, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  (%r11), %ymm0, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        addq    %rsi, %rbx
        addq    %rsi, %rbp
        addq    %rsi, %r10
        addq    %rsi, %r11
        decq    %rdi
        jnz     \P\()_k16
        vmovupd %ymm1, (%r14)
        vmovupd %ymm2, 32(%r14)
        vmovupd %ymm3, 64(%r14)
        vmovupd %ymm4, 96(%r14)
        addq    $128, %r14
        subq    $16, %r12
        jmp     \P\()_v16
\P\()_v4:
        cmpq    $4, %r12
        jb      \P\()_tail
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    \NS(%rsp), %rax
        subq    %r12, %rax
        shlq    $3, %rax
        movq    \RS(%rsp), %rbx
        addq    %rax, %rbx
        movq    \KS(%rsp), %rdi
\P\()_k4:
        vbroadcastsd    -8(%r13,%rdi,8), %ymm0
        vmulpd  (%rbx), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    %rsi, %rbx
        decq    %rdi
        jnz     \P\()_k4
        vmovupd %ymm1, (%r14)
        addq    $32, %r14
        subq    $4, %r12
        jmp     \P\()_v4
\P\()_tail:
        movq    %r12, %rcx
        testq   %rcx, %rcx
        je      \P\()_rdone
        movq    \NS(%rsp), %rax
        subq    %r12, %rax
        shlq    $3, %rax
\P\()_sj:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    \RS(%rsp), %rdx
        addq    %rax, %rdx
        movq    \KS(%rsp), %r8
\P\()_sk:
        vmovsd  -8(%r13,%r8,8), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rsi, %rdx
        decq    %r8
        jnz     \P\()_sk
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        addq    $8, %rax
        decq    %rcx
        jnz     \P\()_sj
\P\()_rdone:
        movq    \KS(%rsp), %rax
        shlq    $3, %rax
        addq    %rax, %r13
        decq    %r15
        jnz     \P\()_rowloop
        .endm

mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp

        # Save register arguments
        movq    %rdi, s_ni(%rsp)
        movq    %rsi, s_nj(%rsp)
        movq    %rdx, s_nk(%rsp)
        movq    %rcx, s_nl(%rsp)
        movq    %r8,  s_nm(%rsp)
        movq    %r9,  s_E(%rsp)

        # Save stack arguments (they now start at rsp+160)
        movq    160(%rsp), %rax
        movq    %rax, s_A(%rsp)
        movq    168(%rsp), %rax
        movq    %rax, s_B(%rsp)
        movq    176(%rsp), %rax
        movq    %rax, s_F(%rsp)
        movq    184(%rsp), %rax
        movq    %rax, s_C(%rsp)
        movq    192(%rsp), %rax
        movq    %rax, s_D(%rsp)
        movq    200(%rsp), %rax
        movq    %rax, s_G(%rsp)

        # E(ni x nj) = A(ni x nk) * B(nk x nj)
        MATMUL  e1, s_ni, s_nk, s_nj, s_E, s_A, s_B

        # F(nj x nl) = C(nj x nm) * D(nm x nl)
        MATMUL  f1, s_nj, s_nm, s_nl, s_F, s_C, s_D

        # G(ni x nl) = E(ni x nj) * F(nj x nl)
        MATMUL  g1, s_ni, s_nj, s_nl, s_G, s_E, s_F

        vzeroupper
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, . - mm3
