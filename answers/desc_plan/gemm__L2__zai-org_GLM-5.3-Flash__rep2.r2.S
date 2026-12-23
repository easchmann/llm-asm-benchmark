# gemm: C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major ((i,j) at i*cols + j).
# GNU assembler, AT&T syntax, System V x86-64. AVX only (no FMA, no AVX-512).
#
# Design notes (correctness first):
#  * Persistent (read-only in all loops, advanced once per row):
#      rbx = &A[i][0], rbp = &C[i][0], r12 = B, r13 = nk,
#      r14 = nj*8, r10 = row counter (ni .. 0)
#  * Everything else is recomputed per row from r14/r13/r12, so no stale
#    cross-row state can ever be used.
#  * Per row: one vector loop over full 4-column chunks (nj>>2 chunks) using
#    one YMM accumulator, then a scalar xmm loop for nj & 3 leftover columns
#    (also the whole row when nj < 4).  Tail handling is scalar, so no access
#    ever crosses a row boundary or the end of the arrays.
#  * Kernel for one chunk (columns j..j+3):
#      acc = 0
#      for k = 0..nk-1: acc += A[i][k] * B[k][j..j+3]
#      C[i][j..j+3] = alpha*acc + beta*C_old
#  * vmovupd/vmovsd/vbroadcastsd(mem) have no alignment requirement;
#    only commutative arithmetic instructions are used, and all four
#    accumulation orders follow ascending k, matching the reference.

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14

    # args: ni=rdi nj=rsi nk=rdx alpha=xmm0 beta=xmm1 C=rcx A=r8 B=r9
    mov %rdx, %r13            # r13 = nk (k limit)
    mov %r8,  %rbx            # rbx = &A[0][0]
    mov %rcx, %rbp            # rbp = &C[0][0]
    mov %r9,  %r12            # r12 = B base
    mov %rsi, %r14
    shl $3, %r14              # r14 = nj*8 (B/C row stride in bytes)
    mov %rdi, %r10            # r10 = ni (row counter)

    vbroadcastsd %xmm0, %ymm13 # ymm13 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm14 # ymm14 = beta  (all lanes)

# ==================== outer loop over rows i of C ====================
.Lrow:
    # fresh per-row state ------------------------------------------
    mov %r14, %r11
    shr $5, %r11              # r11 = number of full 4-column chunks = nj>>2
    xor %r9, %r9              # r9  = column byte offset within the row
    test %r11, %r11
    jz .Ltail

# ---------- vector loop: full 4-column chunks ----------
.Lchunk:
    vxorpd %ymm0, %ymm0, %ymm0           # acc = 0
    mov %r12, %rsi
    add %r9, %rsi                        # rsi = &B[0][j]
    xor %rcx, %rcx                       # rcx = k = 0
.Lck:
    vbroadcastsd (%rbx,%rcx,8), %ymm4    # A[i][k] to all lanes
    vmovupd (%rsi), %ymm5                # B[k][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm9           # a_ik * b_kj
    vaddpd %ymm9, %ymm0, %ymm0           # acc += product
    add %r14, %rsi                       # rsi = &B[k+1][j]
    inc %rcx
    cmp %r13, %rcx                       # k < nk ?
    jb .Lck
    # C[i][j..j+3] = alpha*acc + beta*C_old
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd (%rbp,%r9), %ymm9
    vmulpd %ymm14, %ymm9, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r9)
    add $32, %r9                         # next chunk: +4 columns
    dec %r11
    jnz .Lchunk

# ---------- scalar tail: nj & 3 columns (whole row if nj < 4) ----------
.Ltail:
    mov %r14, %r8
    shr $3, %r8
    and $3, %r8               # r8 = nj & 3 (tail column count)
    test %r8, %r8
    jz .Lrowend
.Lscl:
    vxorpd %xmm2, %xmm2, %xmm2           # acc = 0
    mov %r12, %rsi
    add %r9, %rsi                        # rsi = &B[0][j]
    xor %rcx, %rcx                       # rcx = k = 0
.Lsk:
    vmovsd (%rbx,%rcx,8), %xmm3          # A[i][k]
    vmovsd (%rsi), %xmm5                 # B[k][j]
    vmulsd %xmm3, %xmm5, %xmm5           # a_ik * b_kj
    vaddsd %xmm5, %xmm2, %xmm2           # acc += product
    add %r14, %rsi                       # rsi = &B[k+1][j]
    inc %rcx
    cmp %r13, %rcx                       # k < nk ?
    jb .Lsk
    # C[i][j] = alpha*acc + beta*C_old
    vmulsd %xmm13, %xmm2, %xmm2
    vmovsd (%rbp,%r9), %xmm4
    vmulsd %xmm14, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%r9)
    add $8, %r9                          # next column
    dec %r8
    jnz .Lscl

# ---------- advance to next row ----------
.Lrowend:
    mov %r13, %rax
    shl $3, %rax              # rax = nk*8 (A row stride)
    add %rax, %rbx            # rbx = &A[i+1][0]
    add %r14, %rbp            # rbp = &C[i+1][0]
    dec %r10
    jnz .Lrow

    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
