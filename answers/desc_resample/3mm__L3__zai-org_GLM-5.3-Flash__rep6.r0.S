# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D), using E = A*B (ni x nj) and F = C*D
# (nj x nl) as intermediate products.  All matrices are row-major.
#
# GNU assembler, AT&T syntax, System V ABI, Linux x86-64.
# Uses AVX (256-bit) instructions only; no AVX-512.

    .text
    .globl  mm3
    .type   mm3, @function

# ----------------------------------------------------------------------------
# Macro MATMUL M, K, N, X, Y, Z, ZERO
#
#   Z = X * Y, where X is M x K, Y is K x N, Z is M x N (row-major doubles).
#   M, K, N are 64-bit memory operands holding the sizes;
#   X, Y, Z are 64-bit memory operands holding the base pointers.
#   If ZERO == 1, Z is zeroed first (Z is used as an accumulator);
#   if ZERO == 0, Z is pure output and nothing is read from it.
#
#   Algorithm (cache friendly, no transposes needed):
#     for i in [0,M):
#       for k in [0,K):
#         a = X[i][k]
#         Z[i][j] += a * Y[k][j]   for all j  (vectorized with ymm, 4 doubles)
#
#   Register usage inside the macro:
#     %r11 = M, %rbx = K, %r15 = N   (sizes)
#     %rsi = X base, %rdi = Y base, %rdx = Z base
#     %r8 = i, %r9 = k, %r10 = j
#     %r12 = X row, %r13 = Z row, %r14 = Y row
#     %ymm0 = broadcast scalar, %ymm1 = vector temp
# Numeric local labels (1:..9:) are reused in every expansion; all references
# use the f/b suffix form, which is safe for repeated labels.
# ----------------------------------------------------------------------------
.macro MATMUL M, K, N, X, Y, Z, ZERO
    movq    \X, %rsi                        # X base
    movq    \Y, %rdi                        # Y base
    movq    \Z, %rdx                        # Z base
    movq    \N, %r15                        # N
    movq    \K, %rbx                        # K
    movq    \M, %r11                        # M
.if \ZERO
    # ---- zero Z (M*N doubles) ----
    movq    %r11, %rax
    imulq   %r15, %rax                      # count = M*N
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %ecx, %ecx
7:  leaq    4(%rcx), %r10
    cmpq    %rax, %r10
    ja      8f
    vmovups %ymm0, (%rdx,%rcx,8)            # 4 doubles at a time
    addq    $4, %rcx
    jmp     7b
8:  cmpq    %rax, %rcx
    jae     9f
    vmovsd  %xmm0, (%rdx,%rcx,8)            # scalar remainder
    incq    %rcx
    jmp     8b
9:
.endif
    # ---- main triple loop ----
    xorl    %r8d, %r8d                      # i = 0
1:  cmpq    %r11, %r8
    jae     2f                              # all rows done
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%rsi,%rax,8), %r12             # X row i  (X + i*K)
    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%rdx,%rax,8), %r13             # Z row i  (Z + i*N)
    xorl    %r9d, %r9d                      # k = 0
3:  cmpq    %rbx, %r9
    jae     2f                              # row done -> next i
    vbroadcastsd (%r12,%r9,8), %ymm0        # a = X[i][k]
    movq    %r9, %rax
    imulq   %r15, %rax
    leaq    (%rdi,%rax,8), %r14             # Y row k  (Y + k*N)
    xorl    %r10d, %r10d                    # j = 0
    # --- vectorized inner loop over j: Z[i][j..j+3] += a * Y[k][j..j+3] ---
4:  leaq    4(%r10), %rax
    cmpq    %r15, %rax
    ja      5f                              # fewer than 4 columns left
    vmulpd  (%r14,%r10,8), %ymm0, %ymm1     # a * Y[k][j..j+3]       (unaligned OK, VEX)
    vaddpd  (%r13,%r10,8), %ymm1, %ymm1     # + Z[i][j..j+3]
    vmovups %ymm1, (%r13,%r10,8)            # store back
    addq    $4, %r10
    jmp     4b
    # --- scalar tail loop ---
5:  vmovsd  (%r12,%r9,8), %xmm0             # a (scalar)
    cmpq    %r15, %r10
    jae     6f
    vmulsd  (%r14,%r10,8), %xmm0, %xmm1     # a * Y[k][j]
    vmovsd  (%r13,%r10,8), %xmm2            # Z[i][j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r10,8)
    incq    %r10
    jmp     5b
6:  incq    %r9
    jmp     3b
2:  incq    %r8
    jmp     1b
.endm

# ----------------------------------------------------------------------------
# mm3
#
# Register arguments (System V):
#   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
# Stack arguments (after return address and saved %rbp):
#   16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F,
#   40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
# ----------------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp                       # keeps %rsp 16-byte aligned

    # Spill the register arguments to fixed stack slots.
    movq    %rdi, -8(%rbp)                  # ni
    movq    %rsi, -16(%rbp)                 # nj
    movq    %rdx, -24(%rbp)                 # nk
    movq    %rcx, -32(%rbp)                 # nl
    movq    %r8,  -40(%rbp)                 # nm
    movq    %r9,  -48(%rbp)                 # E

    # ---- Phase 1: E = A * B    (ni x nk) * (nk x nj) -> (ni x nj) ----
    MATMUL  -8(%rbp),  -24(%rbp), -16(%rbp), 16(%rbp),  24(%rbp),  -48(%rbp), 1

    # ---- Phase 2: F = C * D    (nj x nm) * (nm x nl) -> (nj x nl) ----
    MATMUL  -16(%rbp), -40(%rbp), -32(%rbp), 40(%rbp),  48(%rbp),  32(%rbp),  1

    # ---- Phase 3: G = E * F    (ni x nj) * (nj x nl) -> (ni x nl) ----
    # G is output only: no zeroing (ZERO = 0).
    MATMUL  -8(%rbp),  -16(%rbp), -32(%rbp), -48(%rbp), 32(%rbp),  56(%rbp),  0

    vzeroupper                              # avoid AVX<->SSE transition penalties
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
