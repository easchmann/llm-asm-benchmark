# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes  C <- beta*C + alpha * A * A^T  for the lower triangle (j <= i)
# of the n x n matrix C, where A is n x m, both row-major.
# Entries above the diagonal are left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64, AVX/FMA (no AVX-512), no calls.
#
# Fixes over the previous version:
#   * r13 is callee-saved and now really is pushed/popped (it holds the
#     current C row base, so it must survive the call).
#   * The (C element, A row) pairing was inverted: C[i][0] was updated with
#     dot(row i, row i) instead of dot(row 0, row i).  Now both the C element
#     pointer and the A row-j pointer start at column/row i and walk downward
#     together, so C[i][j] correctly receives dot(A row j, A row i).
#
# Register usage (callee-saved ones pushed/popped):
#   rdi = n          (outer bound, kept)
#   rsi = m          (k-loop bound, kept)
#   xmm0 = alpha     (kept)
#   xmm1 = beta      (kept)
#   rbx = i          outer loop counter
#   rbp = byteC = n*8 (C row stride in bytes)
#   r13 = current C row base      (advances by byteC per row)
#   r14 = current A row-i base    (advances by byteA per row)
#   r15 = byteA = m*8 (A row stride in bytes)
#   r10 = C element pointer  (starts at &C[i][i], walks down to &C[i][0])
#   r11 = A row-j pointer    (starts at row i, walks down to row 0)
#   r8  = walk pointer into row i of A (along k)
#   r9  = walk pointer into row j of A (along k)
#   rax, rcx = loop counters / scratch
#   ymm3 = 4-wide dot-product accumulator, xmm2 = scalar accumulator,
#   xmm4, ymm5, ymm6 = temporaries

    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    push    %rbx
    push    %rbp
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r13                  # r13 = C base (current row base)
    mov     %rcx, %r14                  # r14 = A base (current row-i base)
    mov     %rdi, %rbp
    shl     $3, %rbp                    # rbp = byteC = n * 8
    mov     %rsi, %r15
    shl     $3, %r15                    # r15 = byteA = m * 8
    xor     %ebx, %ebx                  # i = 0

.Louter:                                # row i = rbx, rows 0..n-1
    lea     (%r13,%rbx,8), %r10         # r10 = &C[i][i] (diagonal first)
    mov     %r14, %r11                  # Aj starts at Ai (j = i)
    lea     1(%rbx), %rcx               # j-loop trip count = i + 1

.Ljloop:                                # j loop: updates C[i][i], ..., C[i][0]
    mov     %r14, %r8                   # walk pointer into row i of A
    mov     %r11, %r9                   # walk pointer into row j of A
    vpxor   %xmm3, %xmm3, %xmm3         # zero 256-bit vector accumulator

    # ---- vector part: k = 0 .. (m & ~3) - 1 in steps of 4 ----
    mov     %rsi, %rax
    shr     $2, %rax                    # floor(m / 4) vector iterations
    test    %rax, %rax
    je      .Lreduce
.Lvec:
    vmovupd (%r8), %ymm5                # Ai[k..k+3]
    vmovupd (%r9), %ymm6                # Aj[k..k+3]
    vfmadd231pd %ymm6, %ymm5, %ymm3     # acc += vecA * vecB
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jne     .Lvec

.Lreduce:
    # horizontal reduction: ymm3 = [e0 e1 | e2 e3] -> full sum in xmm2[63:0]
    vextractf128 $1, %ymm3, %xmm2       # xmm2 = [e2 e3]
    vaddpd  %xmm3, %xmm2, %xmm2         # xmm2 = [e0+e2, e1+e3]
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[63:0] = (e0+e2)+(e1+e3)

    # ---- scalar tail: last (m & 3) elements ----
    mov     %rsi, %rax
    and     $3, %rax
    test    %rax, %rax
    je      .Lnotail
.Lstail:
    vmovsd  (%r8), %xmm4                # Ai[k]
    vmovsd  (%r9), %xmm5                # Aj[k]
    vfmadd231sd %xmm5, %xmm4, %xmm2     # acc += Ai[k] * Aj[k]
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jne     .Lstail

.Lnotail:
    # C[i][j] = beta * C[i][j] + alpha * s
    vmulsd  %xmm0, %xmm2, %xmm2         # xmm2 = alpha * s
    vmovsd  (%r10), %xmm4               # load C[i][j]
    vfmadd213sd %xmm2, %xmm1, %xmm4     # xmm4 = beta * C[i][j] + alpha * s
    vmovsd  %xmm4, (%r10)               # store back to C[i][j]

    sub     $8, %r10                    # previous C element (column j-1)
    sub     %r15, %r11                  # Aj -= byteA   (row j-1)
    dec     %rcx
    jne     .Ljloop

    # ---- advance to next row ----
    add     %rbp, %r13                  # C row base += byteC
    add     %r15, %r14                  # Ai base    += byteA
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk
