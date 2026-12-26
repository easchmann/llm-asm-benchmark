# =====================================================================
# mm3 - x86-64 GNU assembly (AT&T syntax, System V, Linux)
#
#   void mm3(long ni, long nj, long nk, long nl, long nm,
#            double *E, const double *A, const double *B,
#            double *F, const double *C, const double *D, double *G);
#
#   E = A*B   (A: ni x nk, B: nk x nj -> E: ni x nj)
#   F = C*D   (C: nj x nm, D: nm x nl -> F: nj x nl)
#   G = E*F   (E: ni x nj, F: nj x nl -> G: ni x nl)
#
# Uses only AVX (256-bit VEX) vector instructions (a subset of the
# allowed SSE2/AVX/AVX2).  No FMA, no AVX-512, no function calls.
# All dimensions are handled generically for any value >= 1.
#
# FIX (vs previous version): when the output width p is < 8 there are
# no full 8-column chunks ((p>>3)*64 == 0); the chunk loops were
# do-while loops and still executed once, storing 64 bytes per row and
# writing past the end of C.  Both chunk loops now have an entry guard
# that skips straight to the scalar trailing-column code when the
# chunk byte count is zero.
#
# Argument mapping on entry:
#   %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
#   stack (after +8 ret): A, B, F, C, D, G        (7th..12th args)
#
# Local frame slots (offsets from %rsp inside the function):
#    0:A  8:B  16:F  24:C  32:D  40:G  48:E
#   56:ni 64:nj 72:nk 80:nl 88:nm
# =====================================================================

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

# --------------------------------------------------------------------------
# KMM <id>: C(m x p) = A(m x n) * B(n x p), row-major, all sizes >= 1.
#   in : %rdi=m %rsi=n %rdx=p %rcx=C %r8=A %r9=B
#   out: C fully written (C is never read).
#
#   Two output rows are processed together.  For every 8-column chunk,
#   the k loop accumulates chunk = sum_k a[k]*B[k][chunk] in vector
#   registers (B row chunk loaded once per k, reused by both rows) and
#   stores once at the end.  Trailing p&7 columns use scalar loops.
#   Vector code only touches whole 8-column chunks -> no out-of-bounds
#   reads/writes.  Accumulation order per element is ascending k.
# --------------------------------------------------------------------------
.macro KMM id
    mov   %rdx, %rbp
    shl   $3, %rbp                  # %rbp = p*8  (B/C row stride, bytes)
    mov   %rsi, %r15
    shl   $3, %r15                  # %r15 = n*8  (A row stride, bytes)
    mov   %rdx, %r13
    shr   $3, %r13
    shl   $6, %r13                  # %r13 = (p>>3)*64 : bytes of full chunks
    mov   %rdx, %r14
    and   $7, %r14                  # %r14 = p & 7 (trailing columns)
    lea   (%r13,%r14,8), %rdx       # %rdx = p*8  (one past row end, bytes)
    mov   %r9, %rbx                 # %rbx = B base
    mov   %rdi, %r10                # %r10 = rows left
    # %r8 = A base of current row pair, %rcx = C base of current row pair

.L\id\()_pair:
    cmp   $2, %r10
    jb    .L\id\()_single
    mov   %r8, %rsi                 # %rsi = A row 0 base of this pair
    lea   (%rcx,%rbp), %r9          # %r9  = C row 1 base of this pair
    xor   %r11, %r11                # %r11 = column chunk byte offset
    test  %r13, %r13                # no full chunks when p < 8 -> trailing only
    jz    .L\id\()_trail
.L\id\()_chunk:
    mov   %rsi, %r8                 # %r8 = &A[row0][0]   (+8 per k)
    mov   %rbx, %r12                # %r12 = &B[0][0]     (+p*8 per k)
    vxorps %ymm8, %ymm8, %ymm8
    vxorps %ymm9, %ymm9, %ymm9
    vxorps %ymm10, %ymm10, %ymm10
    vxorps %ymm11, %ymm11, %ymm11
    mov   %r15, %rax
    shr   $3, %rax                  # k = n
.L\id\()_k2:
    vmovupd      (%r12,%r11), %ymm0
    vmovupd      32(%r12,%r11), %ymm1
    vbroadcastsd (%r8), %ymm2
    vbroadcastsd (%r8,%r15), %ymm3
    vmulpd %ymm2, %ymm0, %ymm4
    vmulpd %ymm2, %ymm1, %ymm5
    vmulpd %ymm3, %ymm0, %ymm6
    vmulpd %ymm3, %ymm1, %ymm7
    vaddpd %ymm4, %ymm8, %ymm8
    vaddpd %ymm5, %ymm9, %ymm9
    vaddpd %ymm6, %ymm10, %ymm10
    vaddpd %ymm7, %ymm11, %ymm11
    add   $8, %r8
    add   %rbp, %r12
    dec   %rax
    jnz   .L\id\()_k2
    vmovupd %ymm8,  (%rcx,%r11)
    vmovupd %ymm9,  32(%rcx,%r11)
    vmovupd %ymm10, (%r9,%r11)
    vmovupd %ymm11, 32(%r9,%r11)
    add   $64, %r11
    cmp   %r13, %r11
    jb    .L\id\()_chunk
.L\id\()_trail:
    # ---- trailing columns (p & 7), scalar ----
    test  %r14, %r14
    jz    .L\id\()_afterpair
    mov   %r13, %rdi                # byte offset of first trailing column
.L\id\()_tcol:
    vxorps %xmm3, %xmm3, %xmm3        # row 0 scalar accumulator
    vxorps %xmm4, %xmm4, %xmm4        # row 1 scalar accumulator
    mov   %rsi, %r8
    mov   %rbx, %r12
    add   %rdi, %r12                 # %r12 = &B[0][col]
    mov   %r15, %rax
    shr   $3, %rax
.L\id\()_kt:
    vmovsd (%r12), %xmm0              # B[k][col]
    vmovsd (%r8), %xmm1               # A[row0][k]
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd (%r8,%r15), %xmm2          # A[row1][k]
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    add   $8, %r8
    add   %rbp, %r12
    dec   %rax
    jnz   .L\id\()_kt
    vmovsd %xmm3, (%rcx,%rdi)
    vmovsd %xmm4, (%r9,%rdi)
    add   $8, %rdi
    cmp   %rdx, %rdi
    jb    .L\id\()_tcol
.L\id\()_afterpair:
    lea   (%rsi,%r15,2), %rsi         # advance A base by 2 rows
    lea   (%rcx,%rbp,2), %rcx         # advance C base by 2 rows
    mov   %rsi, %r8                   # keep %r8 = next row-pair A base
    sub   $2, %r10
    jnz   .L\id\()_pair

.L\id\()_single:                      # leftover row (m odd)
    test  %r10, %r10
    jz    .L\id\()_done
    mov   %r8, %rsi
    xor   %r11, %r11
    test  %r13, %r13                 # no full chunks when p < 8 -> trailing only
    jz    .L\id\()_trail1
.L\id\()_chunk1:
    mov   %rsi, %r8
    mov   %rbx, %r12
    vxorps %ymm8, %ymm8, %ymm8
    vxorps %ymm9, %ymm9, %ymm9
    mov   %r15, %rax
    shr   $3, %rax
.L\id\()_k1:
    vmovupd      (%r12,%r11), %ymm0
    vmovupd      32(%r12,%r11), %ymm1
    vbroadcastsd (%r8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm4
    vmulpd %ymm2, %ymm1, %ymm5
    vaddpd %ymm4, %ymm8, %ymm8
    vaddpd %ymm5, %ymm9, %ymm9
    add   $8, %r8
    add   %rbp, %r12
    dec   %rax
    jnz   .L\id\()_k1
    vmovupd %ymm8, (%rcx,%r11)
    vmovupd %ymm9, 32(%rcx,%r11)
    add   $64, %r11
    cmp   %r13, %r11
    jb    .L\id\()_chunk1
.L\id\()_trail1:
    test  %r14, %r14
    jz    .L\id\()_aftersingle
    mov   %r13, %rdi
.L\id\()_tcol1:
    vxorps %xmm3, %xmm3, %xmm3
    mov   %rsi, %r8
    mov   %rbx, %r12
    add   %rdi, %r12
    mov   %r15, %rax
    shr   $3, %rax
.L\id\()_kt1:
    vmovsd (%r12), %xmm0
    vmovsd (%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    add   $8, %r8
    add   %rbp, %r12
    dec   %rax
    jnz   .L\id\()_kt1
    vmovsd %xmm3, (%rcx,%rdi)
    add   $8, %rdi
    cmp   %rdx, %rdi
    jb    .L\id\()_tcol1
.L\id\()_aftersingle:
    add   %r15, %rsi                   # next A row
    add   %rbp, %rcx                   # next C row
    dec   %r10
    jnz   .L\id\()_single
.L\id\()_done:
.endm

# --------------------------------------------------------------------------
mm3:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $96, %rsp

    mov   %r9, 48(%rsp)                # save E (6th argument, %r9)
    mov   152(%rsp), %r10
    mov   %r10, 0(%rsp)                # A
    mov   160(%rsp), %r10
    mov   %r10, 8(%rsp)                # B
    mov   168(%rsp), %r10
    mov   %r10, 16(%rsp)               # F
    mov   176(%rsp), %r10
    mov   %r10, 24(%rsp)               # C
    mov   184(%rsp), %r10
    mov   %r10, 32(%rsp)               # D
    mov   192(%rsp), %r10
    mov   %r10, 40(%rsp)               # G
    mov   %rdi, 56(%rsp)               # ni
    mov   %rsi, 64(%rsp)               # nj
    mov   %rdx, 72(%rsp)               # nk
    mov   %rcx, 80(%rsp)               # nl
    mov   %r8, 88(%rsp)                # nm

    # E = A(ni x nk) * B(nk x nj)
    mov   56(%rsp), %rdi               # m = ni
    mov   72(%rsp), %rsi               # n = nk
    mov   64(%rsp), %rdx               # p = nj
    mov   48(%rsp), %rcx               # C = E
    mov   0(%rsp), %r8                 # A
    mov   8(%rsp), %r9                 # B
    KMM   e

    # F = C(nj x nm) * D(nm x nl)
    mov   64(%rsp), %rdi               # m = nj
    mov   88(%rsp), %rsi               # n = nm
    mov   80(%rsp), %rdx               # p = nl
    mov   16(%rsp), %rcx               # C = F
    mov   24(%rsp), %r8                # A = C
    mov   32(%rsp), %r9                # B = D
    KMM   f

    # G = E(ni x nj) * F(nj x nl)
    mov   56(%rsp), %rdi               # m = ni
    mov   64(%rsp), %rsi               # n = nj
    mov   80(%rsp), %rdx               # p = nl
    mov   40(%rsp), %rcx               # C = G
    mov   48(%rsp), %r8                # A = E
    mov   16(%rsp), %r9                # B = F
    KMM   g

    vzeroupper
    add   $96, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

    .size   mm3, .-mm3
