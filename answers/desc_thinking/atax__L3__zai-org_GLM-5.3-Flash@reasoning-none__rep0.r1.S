# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   Phase 1:  tmp[i] = sum_j A[i][j] * x[j]          (i = 0 .. m-1)
#   Phase 2:  y[j]   = sum_i A[i][j] * tmp[i]        (j = 0 .. n-1)
#
#   i.e. y = A^T * (A * x).  A is m x n row-major (A[i][j] = A[i*n + j]),
#   x has n elements, y has n elements (output, zeroed here first),
#   tmp has m elements (scratch).  Arrays do not overlap.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Uses SSE2/AVX/AVX2 only (no AVX-512).  Makes no calls.
#
# Entry:  rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
# Clobbers: rax, rcx, rdx, rdi, rsi, r8-r11 and xmm/ymm registers.
# Preserves: rbx, rbp, r12-r15 (saved/restored).
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl atax
    .type atax, @function

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- capture arguments / derive loop constants --------------------
    movq    %rdi, %r15              # r15 = m (row count, both phases)
    movq    %rsi, %rdi              # rdi = n (rdi now free as scratch)
    movq    %rdx, %r12              # r12 = A base
    movq    %rcx, %rbx              # rbx = x base
    movq    %r8,  %r14              # r14 = y base
    movq    %r9,  %r13              # r13 = tmp base

    movq    %rdi, %rsi
    shlq    $3,   %rsi              # rsi = 8n bytes: row stride & scalar bound
    movq    %rdi, %r11
    andq    $-4,  %r11              # vector element count n & ~3
    shlq    $3,   %r11              # r11 = vector-part byte bound (mult. of 32)

# ================= phase 1: tmp[i] = sum_j A[i][j] * x[j] ============
    movq    %r15, %r10              # r10 = m (row counter)
    movq    %r12, %rdx              # rdx = current row of A
    movq    %r13, %r9               # r9  = current element of tmp
.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0 (all lanes)
    xorl    %ecx, %ecx              # rcx = byte offset within row / x
.Lp1_vec:
    cmpq    %r11, %rcx              # while (rcx < vector bound)
    jae     .Lp1_tail
    vmovupd (%rdx,%rcx), %ymm1      # A[i][j .. j+3]
    vmovupd (%rbx,%rcx), %ymm2      # x[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = ymm1 * ymm2
    vaddpd  %ymm1, %ymm0, %ymm0     # acc += product
    addq    $32,  %rcx
    jmp     .Lp1_vec
.Lp1_tail:
    cmpq    %rsi, %rcx              # while (rcx < 8n): scalar remainder
    jae     .Lp1_store
    vmovsd  (%rdx,%rcx), %xmm1      # A[i][j]
    vmulsd  (%rbx,%rcx), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += product
    addq    $8,   %rcx
    jmp     .Lp1_tail
.Lp1_store:
    vmovsd  %xmm0, (%r9)            # tmp[i] = result (low 64 bits of acc)
    addq    $8,   %r9               # advance tmp pointer
    addq    %rsi, %rdx              # A += 8n (next row)
    decq    %r10
    jnz     .Lp1_row

# ================= zero y (y is output-only) =========================
    vxorpd  %ymm1, %ymm1, %ymm1    # ymm1 = 0 in all lanes incl. low
    xorl    %ecx, %ecx
.Lz_vec:
    cmpq    %r11, %rcx
    jae     .Lz_tail
    vmovupd %ymm1, (%r14,%rcx)      # y[j .. j+3] = 0
    addq    $32,  %rcx
    jmp     .Lz_vec
.Lz_tail:
    cmpq    %rsi, %rcx
    jae     .Lz_done
    vmovsd  %xmm1, (%r14,%rcx)      # y[j] = 0
    addq    $8,   %rcx
    jmp     .Lz_tail
.Lz_done:

# ============ phase 2: y[j] = sum_i A[i][j] * tmp[i] =================
# Accumulate row-wise: for each i, y[j] += tmp[i] * A[i][j], so A is
# streamed linearly row by row.
    movq    %r12, %rdx              # rdx = A row 0
    movq    %r13, %r9               # r9  = current element of tmp
    movq    %r15, %r10              # r10 = m (row counter)
.Lp2_row:
    vmovsd  (%r9), %xmm2            # scalar load tmp[i] (no alignment needed)
    vbroadcastsd %xmm2, %ymm2       # ymm2 = tmp[i] in all four lanes (AVX2)
    xorl    %ecx, %ecx
.Lp2_vec:
    cmpq    %r11, %rcx
    jae     .Lp2_tail
    vmovupd (%r14,%rcx), %ymm3      # y[j .. j+3]
    vmovupd (%rdx,%rcx), %ymm4      # A[i][j .. j+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # ymm4 = ymm4 * ymm2 (tmp[i] broadcast)
    vaddpd  %ymm4, %ymm3, %ymm3     # ymm3 += ymm4
    vmovupd %ymm3, (%r14,%rcx)
    addq    $32,  %rcx
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %rsi, %rcx
    jae     .Lp2_adv
    vmovsd  (%r14,%rcx), %xmm3      # y[j]
    vmulsd  (%rdx,%rcx), %xmm2, %xmm4   # tmp[i] * A[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3     # y[j] += ...
    vmovsd  %xmm3, (%r14,%rcx)
    addq    $8,   %rcx
    jmp     .Lp2_tail
.Lp2_adv:
    addq    $8,   %r9               # next tmp element (tmp[i+1])
    addq    %rsi, %rdx              # next row of A
    decq    %r10
    jnz     .Lp2_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq   %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
