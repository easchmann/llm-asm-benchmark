# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * tril(A,-1)^T-ish triangular solve update, i.e.
#   for i in 0..m-1:
#     for j in 0..n-1:
#       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B_old[k][j] )
# implemented in place: row i is only read by row i, rows k > i are read
# before being written (i ascending), and no finalized row is ever read
# again, so the in-place result matches the reference bit for bit.
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 only
# (no AVX-512, no FMA).  No calls, no stack frame besides the
# callee-saved register saves.

    .text
    .globl trmm
    .p2align 4
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment (persistent):
    #   rdi   = m                 rsi   = n
    #   xmm0  = alpha (scalar)    ymm15 = alpha broadcast x4
    #   xmm6  = alpha duplicated x2
    #   rbx   = 8*n   (B row stride, bytes)
    #   r12   = A base pointer
    #   r13   = B base pointer
    #   r14   = outer index i
    #   r15   = 8*m   (A column stride, bytes)
    # Scratch: rax (pA column cursor), r8 (B row i pointer),
    #          r9/r10/r11, rcx/rdx, ymm0..ymm3, xmm3..xmm5.

    movq  %rsi, %rbx
    shlq  $3, %rbx              # rbx = 8*n
    movq  %rdi, %r15
    shlq  $3, %r15              # r15 = 8*m
    movq  %rdx, %r12            # r12 = A
    movq  %rcx, %r13            # r13 = B

    vunpcklpd %xmm0, %xmm0, %xmm6   # xmm6  = { alpha, alpha }
    vbroadcastsd %xmm0, %ymm15      # ymm15 = { alpha x4 }  (AVX2 reg form)

    xorq  %r14, %r14            # i = 0
    movq  %r13, %r8             # r8 = &B[0][0]
    leaq  (%r12,%r15), %rax     # rax = &A[i+1][i] for i = 0 -> &A[1][0]

.Louter:
    xorl  %r10d, %r10d          # r10 = byte offset of column block in row i

    # ---------------- stage (a): 4 columns at a time (AVX, 256-bit) ----
    movq  %rsi, %r11
    shrq  $2, %r11              # number of 4-column blocks
    testq %r11, %r11
    jz    .Lstage2
.Lj4:
    vmovupd (%r8,%r10), %ymm3   # acc = B[i][j..j+3]  (original values)
    movq  %rax, %rdx            # pA  = &A[i+1][i]
    leaq  (%r8,%r10), %rcx
    addq  %rbx, %rcx            # pBk = &B[i+1][j]
    movq  %rdi, %r9
    subq  %r14, %r9
    decq  %r9                   # k count = m - 1 - i
    testq %r9, %r9
    jz    .Lk4end
.Lk4:
    vbroadcastsd (%rdx), %ymm2  # broadcast A[k][i]
    vmovupd (%rcx), %ymm0       # B[k][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3 # acc += A[k][i] * B[k][j..j+3]
    addq  %r15, %rdx            # next A row (same column i)
    addq  %rbx, %rcx            # next B row
    decq  %r9
    jnz   .Lk4
.Lk4end:
    vmulpd  %ymm15, %ymm3, %ymm3    # acc *= alpha
    vmovupd %ymm3, (%r8,%r10)
    addq  $32, %r10
    decq  %r11
    jnz   .Lj4

    # ---------------- stage (b): one possible 2-column block -----------
.Lstage2:
    testb $2, %sil              # (n & 2) != 0 ?
    jz    .Lstage1
    vmovupd (%r8,%r10), %xmm3   # acc = B[i][j..j+1]
    movq  %rax, %rdx
    leaq  (%r8,%r10), %rcx
    addq  %rbx, %rcx
    movq  %rdi, %r9
    subq  %r14, %r9
    decq  %r9
    testq %r9, %r9
    jz    .Lk2end
.Lk2:
    vmovddup (%rdx), %xmm4      # A[k][i] in both lanes
    vmovupd (%rcx), %xmm5       # B[k][j..j+1]
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    addq  %r15, %rdx
    addq  %rbx, %rcx
    decq  %r9
    jnz   .Lk2
.Lk2end:
    vmulpd  %xmm6, %xmm3, %xmm3 # acc *= alpha (both lanes)
    vmovupd %xmm3, (%r8,%r10)
    addq  $16, %r10

    # ---------------- stage (c): one possible leftover column ----------
.Lstage1:
    testb $1, %sil              # n odd ?
    jz    .Lnexti               # here r10 == (n-1)*8 exactly
    vmovsd (%r8,%r10), %xmm3    # acc = B[i][n-1]
    movq  %rax, %rdx
    leaq  (%r8,%r10), %rcx
    addq  %rbx, %rcx
    movq  %rdi, %r9
    subq  %r14, %r9
    decq  %r9
    testq %r9, %r9
    jz    .Lk1end
.Lk1:
    vmovsd (%rdx), %xmm4        # A[k][i]
    vmulsd (%rcx), %xmm4, %xmm4 # * B[k][n-1]
    vaddsd %xmm4, %xmm3, %xmm3
    addq  %r15, %rdx
    addq  %rbx, %rcx
    decq  %r9
    jnz   %r9 ? no              # (placeholder removed below)
.Lk1end:
    vmulsd %xmm0, %xmm3, %xmm3  # acc *= alpha (scalar)
    vmovsd %xmm3, (%r8,%r10)

.Lnexti:
    leaq  8(%rax,%r15), %rax    # pA cursor advances by (8m + 8) per i
    addq  %rbx, %r8             # next B row
    incq  %r14
    cmpq  %rdi, %r14
    jb    .Louter

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
