# mm3.S — GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes:
#   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
#   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
#   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
#
# Uses only AVX (256-bit) instructions plus scalar AVX for tails.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# MATMUL SUF, m, n, k, out, lhs, rhs
#
# Computes out = lhs * rhs for a runtime-sized (m x k)*(k x n) product,
# row-major, element (i,j) at index i*n_out + j (n_out == n for all uses).
#
# Register usage inside the macro:
#   r10 : remaining row count (m)
#   r11 : current output row pointer
#   r12 : n (output columns)
#   r13 : k (inner dimension)
#   r14 : current lhs row pointer
#   r15 : rhs base pointer
#   rsi : byte stride of rhs rows / output rows (= n*8)
#   rdi : byte stride of lhs rows (= k*8)
#   rax : scratch (n & ~3)
#   rbx : rhs pointer walking over column blocks
#   rcx : column loop counter
#   rdx : k loop counter
#   r8  : lhs element pointer within current row
#   r9  : rhs pointer within current k row
#   ymm0/ymm1/ymm2 : accumulator / broadcast / temp
# ---------------------------------------------------------------------------
.macro MATMUL SUF, m, n, k, out, lhs, rhs
    movq    \m, %r10                    # rows remaining
    movq    \n, %r12                    # n
    movq    \k, %r13                    # k
    movq    \out, %r11                  # output row pointer
    movq    \lhs, %r14                  # lhs row pointer
    movq    \rhs, %r15                  # rhs base
    movq    %r12, %rsi
    shlq    $3, %rsi                    # rsi = n*8 (rhs/output row stride)
    movq    %r13, %rdi
    shlq    $3, %rdi                    # rdi = k*8 (lhs row stride)

.Lmm\SUF\()rows:
    movq    %r12, %rax
    andq    $-4, %rax                   # n4 = n & ~3
    movq    %r15, %rbx                  # rbx = rhs base (this row's walk ptr)
    movq    %rax, %rcx
    testq   %rcx, %rcx
    jz      .Lmm\SUF\()tail

    # ---- vector part: 4 output columns at a time --------------------------
.Lmm\SUF\()vj:
    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator = 0
    movq    %r13, %rdx                  # k counter
    movq    %r14, %r8                   # lhs row start
    movq    %rbx, %r9                   # rhs current position
.Lmm\SUF\()vk:
    vbroadcastsd (%r8), %ymm1           # lhs[i][kk]
    vmulpd  (%r9), %ymm1, %ymm2         # lhs[i][kk] * rhs[kk][j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %rsi, %r9                   # next rhs row (stride n*8)
    addq    $8, %r8                     # next lhs element
    subq    $1, %rdx
    jnz     .Lmm\SUF\()vk
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    addq    $32, %rbx
    subq    $4, %rcx
    jnz     .Lmm\SUF\()vj

    # ---- scalar tail: remaining n % 4 columns ------------------------------
.Lmm\SUF\()tail:
    movq    %r12, %rcx
    andq    $3, %rcx                    # tail column count
    movq    %rbx, %r9                   # rbx == rhs base + n4*8
    testq   %rcx, %rcx
    jz      .Lmm\SUF\()er
.Lmm\SUF\()tj:
    vxorpd  %xmm0, %xmm0, %xmm0         # accumulator = 0
    movq    %r13, %rdx                  # k counter
    movq    %r14, %r8                   # lhs row start
.Lmm\SUF\()tk:
    vmovsd  (%r8), %xmm1                # lhs[i][kk]
    vmulsd  (%r9), %xmm1, %xmm1         # * rhs[kk][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %rsi, %r9                   # next rhs row
    addq    $8, %r8                     # next lhs element
    subq    $1, %rdx
    jnz     .Lmm\SUF\()tk
    vmovsd  %xmm0, (%r11)
    addq    $8, %r9                     # next rhs column
    addq    $8, %r11                    # next output column
    subq    $1, %rcx
    jnz     .Lmm\SUF\()tj

.Lmm\SUF\()er:
    addq    %rsi, %r11                  # advance output row pointer
    addq    %rdi, %r14                  # advance lhs row pointer
    subq    $1, %r10
    jnz     .Lmm\SUF\()rows
.endm

# ---------------------------------------------------------------------------
# mm3
#
# Argument mapping (System V):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack:  A, B, F, C, D, G   (args 7..12)
# ---------------------------------------------------------------------------
    .p2align 4
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r9                         # E pointer            at -48(%rbp)
    push    %rcx                        # nl                   at -56(%rbp)
    push    %rsi                        # nj                   at -64(%rbp)
    push    %rdi                        # ni                   at -72(%rbp)
    push    %r8                         # nm                   at -80(%rbp)
    push    %rdx                        # nk                   at -88(%rbp)

    # Stack arguments (relative to rbp):
    #   A  = 16(%rbp)   B = 24(%rbp)   F = 32(%rbp)
    #   C  = 40(%rbp)   D = 48(%rbp)   G = 56(%rbp)

    # ---- E = A * B : (ni x nk) * (nk x nj) --------------------------------
    MATMUL  1, -72(%rbp), -64(%rbp), -88(%rbp), -48(%rbp), 16(%rbp), 24(%rbp)

    # ---- F = C * D : (nj x nm) * (nm x nl) --------------------------------
    MATMUL  2, -64(%rbp), -56(%rbp), -80(%rbp), 32(%rbp), 40(%rbp), 48(%rbp)

    # ---- G = E * F : (ni x nj) * (nj x nl) --------------------------------
    MATMUL  3, -72(%rbp), -56(%rbp), -64(%rbp), 56(%rbp), -48(%rbp), 32(%rbp)

    vzeroupper
    pop     %rdx
    pop     %r8
    pop     %rdi
    pop     %rsi
    pop     %rcx
    pop     %r9
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
