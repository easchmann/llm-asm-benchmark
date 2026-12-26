#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64: m = RDI, n = RSI, alpha = XMM0[0], A = RDX, B = RCX
#
# Computes, for unit lower triangular A and m x n B (row major):
#   B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
#
# Only entries strictly below the diagonal of A are ever read.
#
    .text
    .globl trmm
    .type  trmm,@function
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # RBX = 8*m  : byte stride between rows of A (A column stride)
    leaq   (,%rdi,8), %rbx
    # RBP = 8*n  : byte stride between rows of B (B row stride)
    leaq   (,%rsi,8), %rbp
    # R14 = B (kept for documentation; R8 is the running B row pointer)
    movq   %rcx, %r14
    movq   %rcx, %r8                          # R8 = B row 0
    # R12 = &A[i+1][i]; starts at &A[1][0] = A + 8*m
    leaq   (%rdx,%rbx), %r12
    # YMM3 = alpha broadcast to all 4 lanes.
    # XMM7 = scalar alpha for the tail loop.
    # IMPORTANT: both copies are made from XMM0 *now*, before YMM0 (whose
    # low lane IS XMM0) is used as the accumulator, which would otherwise
    # clobber alpha.  (This was the bug: the tail multiplied by whatever
    # was left in XMM0 instead of alpha.)
    vbroadcastsd %xmm0, %ymm3
    movapd       %xmm0, %xmm7
    # R15 = outer loop countdown (m iterations)
    movq   %rdi, %r15

.Louter:
    # RDX = k-loop trip count = m - 1 - i
    leaq   -1(%r15), %rdx
    # R11 = B row i+1 (first source row for this i)
    leaq   (%r8,%rbp), %r11
    # R10 = 8*n - 32 : last valid byte offset for a full 4-double block.
    # Can be negative when n < 4, hence the SIGNED comparison below.
    leaq   -32(%rbp), %r10
    # R9 = byte offset 8*j within the current B row
    xorl   %r9d, %r9d

    # ---------------- vector part: full 4-double column blocks ----------
.Lcol:
    cmpq   %r10, %r9
    jg     .Ltail                             # R9 > R10 -> scalar tail
    vmovupd (%r8,%r9), %ymm0                  # YMM0 = B[i][j..j+3]
    movq   %r12, %rax                         # RAX = &A[i+1][i]
    leaq   (%r11,%r9), %r13                   # R13 = &B[i+1][j]
    movq   %rdx, %rcx                         # RCX = k trip count
    testq  %rcx, %rcx
    jz     .Lscale
.Lkv:
    movsd  (%rax), %xmm1                      # A[k][i]
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r13), %ymm2                     # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0                # B[i][j..j+3] += A[k][i]*B[k][j..j+3]
    addq   %rbx, %rax                         # next row of A, same column i
    addq   %rbp, %r13                         # next row of B, same columns
    decq   %rcx
    jnz    .Lkv
.Lscale:
    vmulpd %ymm3, %ymm0, %ymm0                # * alpha
    vmovupd %ymm0, (%r8,%r9)                  # store B[i][j..j+3]
    addq   $32, %r9
    jmp    .Lcol

    # ---------------- scalar tail: remaining 1..3 columns ---------------
.Ltail:
    cmpq   %rbp, %r9
    jge    .Lnext                             # R9 >= 8*n -> done with row i
    movsd  (%r8,%r9), %xmm2                   # XMM2 = B[i][j]
    movq   %r12, %rax
    leaq   (%r11,%r9), %r13
    movq   %rdx, %rcx
    testq  %rcx, %rcx
    jz     .Ltscale
.Ltk:
    movsd  (%rax), %xmm1                      # A[k][i]
    mulsd  (%r13), %xmm1                      # * B[k][j]
    addsd  %xmm1, %xmm2                       # B[i][j] += ...
    addq   %rbx, %rax
    addq   %rbp, %r13
    decq   %rcx
    jnz    .Ltk
.Ltscale:
    mulsd  %xmm7, %xmm2                       # * alpha (scalar, from XMM7)
    movsd  %xmm2, (%r8,%r9)
    addq   $8, %r9
    jmp    .Ltail

    # ---------------- advance to next row i -----------------------------
.Lnext:
    addq   %rbp, %r8                          # B row i -> B row i+1
    addq   %rbx, %r12                         # &A[i+1][i] -> one row down
    addq   $8, %r12                           # ... and one column right
    decq   %r15
    jnz    .Louter

    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret
.Lend_trmm:
    .size trmm, .Lend_trmm - trmm
