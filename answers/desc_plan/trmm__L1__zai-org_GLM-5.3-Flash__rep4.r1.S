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
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # --- argument capture ---------------------------------------------------
    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A base
    mov     %rcx, %r15          # r15 = B base
    vmovapd %xmm0, %xmm13       # xmm13 = alpha (scalar), AT&T: src, dst
    vbroadcastsd %xmm13, %ymm14 # ymm14 = alpha broadcast to 4 lanes

    # --- constant strides (bytes) ------------------------------------------
    mov     %r12, %rbp
    shl     $3, %rbp            # rbp = strideA = 8*m
    mov     %r13, %rsi
    shl     $3, %rsi            # rsi = strideB = 8*n

    xor     %ebx, %ebx          # rbx = i = 0

.LrowLoop:
    # rdi = Pi = &B[i][0] = B_base + 8*i*n
    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rdi

    # r8 = k-trip count = m - 1 - i (may be 0: epilogues still must run)
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax
    mov     %rax, %r8

    # r9 = &A[i+1][i] = A_base + 8*((i+1)*m + i)
    mov     %rbx, %rdx
    imul    %r12, %rdx          # i*m
    add     %rbx, %rdx          # i*m + i
    add     %r12, %rdx          # i*m + i + m
    lea     (%r14,%rdx,8), %r9

    # ------------------------------------------------------------------
    # (c) vector path: floor(n/4) blocks of 4 columns of row i
    #     rdi walks the store location (Pi + 8*j), +32 per block
    # ------------------------------------------------------------------
    mov     %r13, %rax
    shr     $2, %rax            # number of full 4-column blocks
    test    %rax, %rax
    jz      .LvecDone

.LvecBlock:
    vxorpd  %ymm0, %ymm0, %ymm0 # acc_vec = 0
    mov     %r9, %r10           # A walk pointer: &A[k][i], k starts at i+1
    lea     (%rdi,%rsi), %r11   # B walk pointer: &B[i+1][j]
    mov     %r8, %rcx           # k-loop count
    test    %rcx, %rcx
    jz      .LvecEpi
.LvecK:
    vmovsd  (%r10), %xmm1       # load A[k][i] (8-byte load: page-safe)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = A[k][i] in all 4 lanes
    vmovupd (%r11), %ymm2       # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %rbp, %r10          # next row of A, same column i
    add     %rsi, %r11          # next row of B, same columns
    dec     %rcx
    jnz     .LvecK
.LvecEpi:
    vmovupd (%rdi), %ymm2       # current B[i][j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0 # * alpha
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rax
    jnz     .LvecBlock
.LvecDone:

    # ------------------------------------------------------------------
    # (d) scalar tail path: the last (n & 3) columns, one column at a
    #     time.  Even when the k-trip count is 0 the epilogue runs, so
    #     the column is still written as alpha * B[i][c].
    # ------------------------------------------------------------------
    mov     %r13, %rax
    and     $3, %rax            # number of tail columns (1..3 here)
    test    %rax, %rax
    jz      .LrowNext

    # r11 = k-walk start for first tail column: &B[i+1][n&~3]
    lea     (%rdi,%rsi), %r11

.LtailCol:
    vxorpd  %xmm5, %xmm5, %xmm5 # scalar accumulator
    mov     %r9, %r10           # A walk pointer (&A[k][i])
    mov     %r11, %rdx          # B walk pointer (&B[k][c], k = i+1)
    mov     %r8, %rcx
    test    %rcx, %rcx
    jz      .LtailEpi
.LtailK:
    vmovsd  (%r10), %xmm4       # A[k][i]
    vmovsd  (%rdx), %xmm0       # B[k][c]
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    add     %rsi, %rdx
    add     %rbp, %r10
    dec     %rcx
    jnz     .LtailK
.LtailEpi:
    vmovsd  (%rdi), %xmm0       # current B[i][c]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0 # * alpha
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi            # next tail column store slot
    add     $8, %r11            # next tail column k-walk start
    dec     %rax
    jnz     .LtailCol

.LrowNext:
    inc     %rbx
    cmp     %r12, %rbx
    jb      .LrowLoop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
