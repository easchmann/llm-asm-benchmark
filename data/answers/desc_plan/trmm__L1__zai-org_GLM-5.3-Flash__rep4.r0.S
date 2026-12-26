# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Unit-lower-triangular solve applied row-wise to B (row-major), i.e.:
#   for i = 0 .. m-1:
#     for j = 0 .. n-1:
#       B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# Rows of B are produced in increasing i order, and each row is fully
# updated (loaded B[i][j] added, alpha applied, stored) before row i+1
# starts, so later rows read the already-finalized values, as required.
#
# Vector path: AVX (256-bit) blocks of 4 columns; the A[k][i] broadcast
# uses the single AVX2 broadcast instruction.  The 1..3 trailing columns
# (n mod 4) are handled with scalar AVX double instructions.
# Every access to B is an unaligned vmovupd/vmovsd; every access to A is
# an 8-byte scalar load (no wide memory operands), so no page-boundary
# hazards exist.
# ---------------------------------------------------------------------------
    .text
    .globl trmm
    .p2align 5
trmm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    # --- argument capture ---------------------------------------------------
    mov     r12, rdi            # r12 = m
    mov     r13, rsi            # r13 = n
    mov     r14, rdx            # r14 = A base
    mov     r15, rcx            # r15 = B base
    movapd  xmm13, xmm0         # xmm13 = alpha (scalar)
    vbroadcastsd ymm14, xmm13    # ymm14 = alpha broadcast to 4 lanes

    # --- constant strides (bytes) ------------------------------------------
    mov     rbp, r12
    shl     rbp, 3              # rbp = strideA = 8*m
    mov     rsi, r13
    shl     rsi, 3              # rsi = strideB = 8*n

    xor     ebx, ebx            # rbx = i = 0

.LrowLoop:
    # rdi = Pi = &B[i][0] = B_base + 8*i*n
    mov     rax, rbx
    imul    rax, r13
    lea     rdi, [r15 + rax*8]

    # r8 = k-trip count = m - 1 - i (may be 0: epilogues still must run)
    mov     rax, r12
    sub     rax, rbx
    dec     rax
    mov     r8, rax

    # r9 = &A[i+1][i] = A_base + 8*((i+1)*m + i)
    mov     rdx, rbx
    imul    rdx, r12            # i*m
    add     rdx, rbx            # i*m + i
    add     rdx, r12            # i*m + i + m
    lea     r9, [r14 + rdx*8]

    # ------------------------------------------------------------------
    # (c) vector path: floor(n/4) blocks of 4 columns of row i
    #     rdi walks the store location (Pi + 8*j), +32 per block
    # ------------------------------------------------------------------
    mov     rax, r13
    shr     rax, 2              # number of full 4-column blocks
    test    rax, rax
    jz      .LvecDone

.LvecBlock:
    vxorpd  ymm0, ymm0, ymm0    # acc_vec = 0
    mov     r10, r9             # A walk pointer: &A[k][i], k starts at i+1
    lea     r11, [rdi + rsi]    # B walk pointer: &B[i+1][j]
    mov     rcx, r8             # k-loop count
    test    rcx, rcx
    jz      .LvecEpi
.LvecK:
    vmovsd  xmm1, [r10]         # load A[k][i] (8-byte load: page-safe)
    vbroadcastsd ymm1, xmm1     # ymm1 = A[k][i] in all 4 lanes
    vmovupd ymm2, [r11]         # B[k][j..j+3]
    vmulpd  ymm2, ymm2, ymm1
    vaddpd  ymm0, ymm0, ymm2
    add     r10, rbp            # next row of A, same column i
    add     r11, rsi            # next row of B, same columns
    dec     rcx
    jnz     .LvecK
.LvecEpi:
    vmovupd ymm2, [rdi]         # current B[i][j..j+3]
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm14   # * alpha
    vmovupd [rdi], ymm0
    add     rdi, 32
    dec     rax
    jnz     .LvecBlock
.LvecDone:

    # ------------------------------------------------------------------
    # (d) scalar tail path: the last (n & 3) columns, one column at a
    #     time.  Even when the k-trip count is 0 the epilogue runs, so
    #     the column is still written as alpha * B[i][c].
    # ------------------------------------------------------------------
    mov     rax, r13
    and     rax, 3              # number of tail columns (1..3 here)
    test    rax, rax
    jz      .LrowNext

    # r11 = k-walk start for first tail column: &B[i+1][n&~3]
    lea     r11, [rdi + rsi]

.LtailCol:
    vxorpd  xmm5, xmm5, xmm5    # scalar accumulator
    mov     r10, r9             # A walk pointer (&A[k][i])
    mov     rdx, r11            # B walk pointer (&B[k][c], k = i+1)
    mov     rcx, r8
    test    rcx, rcx
    jz      .LtailEpi
.LtailK:
    vmovsd  xmm4, [r10]         # A[k][i]
    vmovsd  xmm0, [rdx]         # B[k][c]
    vmulsd  xmm0, xmm0, xmm4
    vaddsd  xmm5, xmm5, xmm0
    add     rdx, rsi
    add     r10, rbp
    dec     rcx
    jnz     .LtailK
.LtailEpi:
    vmovsd  xmm0, [rdi]         # current B[i][c]
    vaddsd  xmm0, xmm0, xmm5
    vmulsd  xmm0, xmm0, xmm13   # * alpha
    vmovsd  [rdi], xmm0
    add     rdi, 8              # next tail column store slot
    add     r11, 8              # next tail column k-walk start
    dec     rax
    jnz     .LtailCol

.LrowNext:
    inc     rbx
    cmp     rbx, r12
    jb      .LrowLoop

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
