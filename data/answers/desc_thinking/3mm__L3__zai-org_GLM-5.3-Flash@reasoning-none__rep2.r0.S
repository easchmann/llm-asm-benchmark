# mm3.S --  G = (A*B) * (C*D), using E = A*B and F = C*D as scratch space.
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses only SSE2/AVX(1) instructions (no FMA3, no AVX-512), no calls.

    .text
    .globl  mm3
    .type   mm3, @function

# rbp-relative frame slots (pushed registers occupy -8 .. -40)
    .set    O_NI,  -48
    .set    O_NJ,  -56
    .set    O_NK,  -64
    .set    O_NL,  -72
    .set    O_NM,  -80
    .set    O_E,   -88
    .set    O_A,   -96
    .set    O_B,   -104
    .set    O_F,   -112
    .set    O_C,   -120
    .set    O_D,   -128
    .set    O_G,   -136

# ---------------------------------------------------------------------------
# MACRO  MATMUL name, M_off, N_off, K_off, A_off, B_off, C_off
#   Computes C(M x N) = A(M x K) * B(K x N), doubles, row-major.
#   Sizes and base pointers are read from rbp-relative slots.
#   Clobbers rax, rcx, rdx, rsi, rdi, r8-r11, xmm/ymm0-5.
#   (rbx and r12-r15 are callee-saved and preserved by mm3.)
#   Inner-product form: for every row of A, sweep column-blocks of B,
#   accumulating 4-wide vectors, so C is only written, never read back.
# ---------------------------------------------------------------------------
.macro MATMUL NAME, OFF_M, OFF_N, OFF_K, OFF_A, OFF_B, OFF_C
\NAME\()_row_init:
    movq    \OFF_M(%rbp), %rbx        # M
    movq    \OFF_N(%rbp), %r12        # N
    movq    \OFF_K(%rbp), %r13        # K
    movq    \OFF_B(%rbp), %r15        # B base pointer
    movq    \OFF_C(%rbp), %rsi        # C base / current row pointer
    movq    \OFF_A(%rbp), %r9         # A base / current row pointer
    movq    %r12, %r14
    shlq    $3, %r14                  # row stride of B and C in bytes
    xorl    %eax, %eax                # i = 0

\NAME\()_row_loop:
    movq    %rsi, %r10                # walking pointer inside C row i
    movq    %r12, %rcx                # remaining columns of this row
\NAME\()_col_blk:
    cmpq    $4, %rcx
    jb      \NAME\()_tail_cols
    movq    %r12, %r11
    subq    %rcx, %r11                # first column of this 4-wide block
    leaq    (%r15,%r11,8), %r8        # B element pointer (row k = 0)
    vxorps  %ymm4, %ymm4, %ymm4       # accumulator (chain 1)
    vxorps  %ymm5, %ymm5, %ymm5       # accumulator (chain 2)
    movq    %r9, %rdi                 # A element pointer (k = 0)
    xorl    %edx, %edx                # k = 0
    movq    %r13, %r11
    andq    $-2, %r11                 # even part of K
\NAME\()_k_pair:
    cmpq    %r11, %rdx
    jae     \NAME\()_k_last
    vbroadcastsd (%rdi), %ymm0        # A[i][k]
    vmulpd  (%r8), %ymm0, %ymm1       # B[k][j..j+3] * A[i][k]
    vaddpd  %ymm1, %ymm4, %ymm4
    vbroadcastsd 8(%rdi), %ymm0       # A[i][k+1]
    vmulpd  (%r8,%r14), %ymm0, %ymm2  # B[k+1][j..j+3] * A[i][k+1]
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $16, %rdi
    leaq    (%r8,%r14,2), %r8
    addq    $2, %rdx
    jmp     \NAME\()_k_pair
\NAME\()_k_last:                      # odd leftover k
    cmpq    %r13, %rdx
    jae     \NAME\()_k_done
    vbroadcastsd (%rdi), %ymm0
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
\NAME\()_k_done:
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)             # C[i][j..j+3]
    addq    $32, %r10
    subq    $4, %rcx
    jmp     \NAME\()_col_blk

\NAME\()_tail_cols:                   # N % 4 leftover columns, scalar
    testq   %rcx, %rcx
    jz      \NAME\()_row_end
\NAME\()_tail_col:
    movq    %r12, %r11
    subq    %rcx, %r11                # absolute column index j
    leaq    (%r15,%r11,8), %r8        # &B[0][j]
    movq    %r9, %rdi                 # &A[i][0]
    xorl    %edx, %edx
    vxorps  %xmm0, %xmm0, %xmm0       # scalar accumulator
\NAME\()_tail_k:
    cmpq    %r13, %rdx
    jae     \NAME\()_tail_store
    vmovsd  (%rdi), %xmm1             # A[i][k]
    vmulsd  (%r8), %xmm1, %xmm1       # * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdi
    addq    %r14, %r8
    incq    %rdx
    jmp     \NAME\()_tail_k
\NAME\()_tail_store:
    vmovsd  %xmm0, (%r10)             # C[i][j]
    addq    $8, %r10
    decq    %rcx
    jnz     \NAME\()_tail_col
\NAME\()_row_end:
    movq    %r13, %r11
    shlq    $3, %r11
    addq    %r11, %r9                 # advance A row pointer
    addq    %r14, %rsi                # advance C row pointer
    incq    %rax
    cmpq    %rbx, %rax
    jb      \NAME\()_row_loop
.endm

    .p2align 4
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    # Save arguments to the stack frame.
    movq    %rdi, O_NI(%rbp)          # ni
    movq    %rsi, O_NJ(%rbp)          # nj
    movq    %rdx, O_NK(%rbp)          # nk
    movq    %rcx, O_NL(%rbp)          # nl
    movq    %r8,  O_NM(%rbp)          # nm
    movq    %r9,  O_E(%rbp)           # E
    movq    16(%rbp), %rax
    movq    %rax, O_A(%rbp)           # A
    movq    24(%rbp), %rax
    movq    %rax, O_B(%rbp)           # B
    movq    32(%rbp), %rax
    movq    %rax, O_F(%rbp)           # F
    movq    40(%rbp), %rax
    movq    %rax, O_C(%rbp)           # C
    movq    48(%rbp), %rax
    movq    %rax, O_D(%rbp)           # D
    movq    56(%rbp), %rax
    movq    %rax, O_G(%rbp)           # G

    # E = A * B : (ni x nj) = (ni x nk) * (nk x nj)
    MATMUL  mulE, O_NI, O_NJ, O_NK, O_A, O_B, O_E

    # F = C * D : (nj x nl) = (nj x nm) * (nm x nl)
    MATMUL  mulF, O_NJ, O_NL, O_NM, O_C, O_D, O_F

    # G = E * F : (ni x nl) = (ni x nj) * (nj x nl)
    MATMUL  mulG, O_NI, O_NL, O_NJ, O_E, O_F, O_G

    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
