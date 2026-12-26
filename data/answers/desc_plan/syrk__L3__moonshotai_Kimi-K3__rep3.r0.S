# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for 0 <= j <= i < n
# Upper triangle of C (j > i) is left untouched.
#
# SysV AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# GNU as, AT&T syntax. AVX/AVX2 only (no AVX-512, no FMA). Leaf function.

    .text
    .p2align 4
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm8     # ymm8 = alpha (all lanes; low lane = scalar alpha)
    vbroadcastsd %xmm1, %ymm9     # ymm9 = beta  (all lanes; low lane = scalar beta)
    leaq    (,%rsi,8), %r8        # r8  = 8*m = row stride of A in bytes
    leaq    (,%rdi,8), %r9        # r9  = 8*n = row stride of C in bytes
    movq    %rdx, %rbx            # rbx = &C[i][0], advances by r9 per row
    movq    %rcx, %r14            # r14 = &A[i][0], advances by r8 per row
    xorl    %r12d, %r12d          # r12 = i = 0

.Louter_loop:
    cmpq    %rdi, %r12            # while (i < n)
    jge     .Ldone
    leaq    -3(%r12), %rbp        # rbp = i-3: largest j that may start a 4-block
    xorl    %r13d, %r13d          # r13 = j = 0
    movq    %rcx, %r15            # r15 = &A[j][0]

# =====================================================================
# J4 kernel: process columns j..j+3 at once (requires j+3 <= i).
# Four dots (row i with rows j..j+3), four independent vector chains.
# =====================================================================
.Lj4_test:
    cmpq    %rbp, %r13            # while (j <= i-3)
    jg      .Lj4_done

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator, column j+0
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator, column j+1
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator, column j+2
    vxorpd  %ymm3, %ymm3, %ymm3   # accumulator, column j+3
    movq    %r14, %rax            # rax walks row i of A
    movq    %r15, %r11            # r11 walks row j+0
    leaq    (%r15,%r8,2), %rdx
    leaq    (%rdx,%r8), %rdx      # rdx walks row j+3 (rows j+1,j+2 via r11+r8,[r11+r8*2])

    movq    %rsi, %r10            # vector steps: m/4
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lj4_tail_setup
    .p2align 4
.Lj4_kloop:
    vmovupd (%rax), %ymm4         # row i, loaded once for all four columns
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%r11,%r8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  (%r11,%r8,2), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $32, %rax
    addq    $32, %r11
    addq    $32, %rdx
    subq    $1, %r10
    jnz     .Lj4_kloop

.Lj4_tail_setup:
    vxorpd  %xmm4, %xmm4, %xmm4   # scalar-tail accumulators (zeroed even if m%4==0)
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    movq    %rsi, %r10            # scalar steps: m%4
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lj4_reduce
.Lj4_tloop:
    vmovsd  (%rax), %xmm10        # A[i][k]
    vmovsd  (%r11), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm4, %xmm4
    vmovsd  (%r11,%r8), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm5, %xmm5
    vmovsd  (%r11,%r8,2), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vmovsd  (%rdx), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7
    addq    $8, %rax
    addq    $8, %r11
    addq    $8, %rdx
    subq    $1, %r10
    jnz     .Lj4_tloop

.Lj4_reduce:
    # reduce each ymm accumulator to a scalar dot product, add scalar tail
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm10, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm10
    vaddsd  %xmm10, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0   # xmm0 = dot(row i, row j+0)

    vextractf128 $1, %ymm1, %xmm10
    vaddpd  %xmm10, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm10
    vaddsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1   # xmm1 = dot(row i, row j+1)

    vextractf128 $1, %ymm2, %xmm10
    vaddpd  %xmm10, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2   # xmm2 = dot(row i, row j+2)

    vextractf128 $1, %ymm3, %xmm10
    vaddpd  %xmm10, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3   # xmm3 = dot(row i, row j+3)

    # pack four dots into one ymm: [d0,d1,d2,d3]
    vunpcklpd %xmm1, %xmm0, %xmm0 # [d0,d1]
    vunpcklpd %xmm3, %xmm2, %xmm2 # [d2,d3]
    vinsertf128 $1, %xmm2, %ymm0, %ymm0

    # C[i][j..j+3] = beta*C[i][j..j+3] + alpha*dots   (one 256-bit RMW)
    leaq    (%rbx,%r13,8), %rax
    vmovupd (%rax), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $4, %r13
    leaq    (%r15,%r8,4), %r15    # &A[j][0] -> &A[j+4][0]
    jmp     .Lj4_test
.Lj4_done:

# =====================================================================
# J1 kernel: single column j (covers leftovers and the diagonal j == i).
# Dot of A row i with A row j, 4-way unrolled over k, then C[i][j] RMW.
# =====================================================================
.Lj1_test:
    cmpq    %r12, %r13            # while (j <= i)
    jg      .Lj1_done

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r14, %rax            # walk row i
    movq    %r15, %rdx            # walk row j

    movq    %rsi, %r10            # 16-double chunks: m/16
    shrq    $4, %r10
    testq   %r10, %r10
    jz      .Lj1_fold
    .p2align 4
.Lj1_k16:
    vmovupd (%rax), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm4
    vmulpd  32(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%rax), %ymm4
    vmulpd  64(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd 96(%rax), %ymm4
    vmulpd  96(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $128, %rax
    addq    $128, %rdx
    subq    $1, %r10
    jnz     .Lj1_k16

.Lj1_fold:
    vaddpd  %ymm1, %ymm0, %ymm0   # tree-fold partial sums into ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %rsi, %r10            # leftover 4-double chunks: (m%16)/4
    shrq    $2, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lj1_hsum
.Lj1_k4:
    vmovupd (%rax), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rdx
    subq    $1, %r10
    jnz     .Lj1_k4

.Lj1_hsum:
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm10, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm10
    vaddsd  %xmm10, %xmm0, %xmm0  # xmm0 = partial dot

    movq    %rsi, %r10            # scalar leftovers: m%4
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lj1_cupd
.Lj1_k1:
    vmovsd  (%rax), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdx
    subq    $1, %r10
    jnz     .Lj1_k1

.Lj1_cupd:
    # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm8, %xmm0, %xmm0
    leaq    (%rbx,%r13,8), %rax
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    addq    $1, %r13
    addq    %r8, %r15             # &A[j][0] -> &A[j+1][0]
    jmp     .Lj1_test
.Lj1_done:

    addq    %r9, %rbx             # next C row
    addq    %r8, %r14             # next A row i
    addq    $1, %r12
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
