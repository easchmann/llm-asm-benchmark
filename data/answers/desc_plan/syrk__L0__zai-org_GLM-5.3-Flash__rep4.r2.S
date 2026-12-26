# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for 0 <= j <= i < n:
#   C[i*n+j] = beta * C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
# Only the lower triangle (j <= i) of C is touched; the upper triangle of C is
# never addressed, hence left unchanged.
#
# Strategy: j-outer / k-inner dot-product form.  A[i][k] and A[j][k] are read
# with unit stride, and each C element is written exactly once, so masking is
# never needed.  No FMA3 (separate CPU feature); only SSE2/AVX(V2) opcodes.
#
# Register mapping (SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A):
#   rax  = n                  r13  = A base
#   rbx  = C row ptr          r12  = A row-i ptr
#   rbp  = A row-j ptr        rdi  = current C element ptr
#   r14  = i, r15 = j         rsi  = k byte offset (scratch)
#   rcx  = k-loop limit (scratch)
#   xmm15 = alpha, xmm14 = beta
#   ymm3/ymm4 = two vector dot accumulators (latency hiding)
#   xmm6 = scalar-tail accumulator, xmm5/xmm2/ymm0/ymm1 = scratch
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vmovaps %xmm0, %xmm15        # xmm15 = alpha
    vmovaps %xmm1, %xmm14        # xmm14 = beta
    movq    %rcx, %r13           # r13 = A base pointer
    movq    %rdi, %rax           # rax = n
    movq    %rsi, %r8
    shlq    $3, %r8              # r8  = m*8  (A row stride in bytes)
    movq    %rax, %r9
    shlq    $3, %r9              # r9  = n*8  (C row stride in bytes)
    movq    %rdx, %rbx
    subq    %r9, %rbx            # C row ptr, pre-decremented (add r9 at top of i loop)
    movq    %r13, %r12
    subq    %r8, %r12            # A row-i ptr, pre-decremented (add r8 at top of i loop)
    xorl    %r14d, %r14d         # i = 0

.Li_loop:
    addq    %r9, %rbx            # rbx = C + i*n*8
    addq    %r8, %r12            # r12 = A + i*m*8
    movq    %r13, %rbp           # rbp = A base == A row 0 at j = 0
                                 # (fixed: previously initialized to A - r8, so
                                 #  the j=0 iteration read the row before A and
                                 #  every j was shifted by one row)
    movq    %rbx, %rdi           # C element pointer starts at row beginning
    xorl    %r15d, %r15d         # j = 0

.Lj_loop:
    vpxor   %xmm3, %xmm3, %xmm3  # zero vector accumulator 1 (clears full ymm3)
    vpxor   %xmm4, %xmm4, %xmm4  # zero vector accumulator 2 (clears full ymm4)
    vpxor   %xmm6, %xmm6, %xmm6  # zero scalar tail accumulator
    xorl    %esi, %esi           # k byte offset = 0

    # --- vector pass, unrolled x2: loop while off <= m*8 - 64 ---
    movq    %r8, %rcx
    subq    $64, %rcx
    jc      .Ltail1              # m*8 < 64: no room for a 2x block
.Lvec2:
    vmovupd (%r12,%rsi), %ymm0   # A[i][k..k+3]
    vmovupd (%rbp,%rsi), %ymm1   # A[j][k..k+3]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd 32(%r12,%rsi), %ymm0 # A[i][k+4..k+7]
    vmovupd 32(%rbp,%rsi), %ymm1 # A[j][k+4..k+7]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $64, %rsi
    cmpq    %rcx, %rsi
    jbe     .Lvec2

    # --- vector pass, single block: loop while off <= m*8 - 32 ---
.Ltail1:
    movq    %r8, %rcx
    subq    $32, %rcx
    jc      .LtailS              # m*8 < 32: vector loop never runs
.Lv1cond:
    cmpq    %rcx, %rsi
    ja      .LtailS
.Lvec1:
    vmovupd (%r12,%rsi), %ymm0
    vmovupd (%rbp,%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $32, %rsi
    jmp     .Lv1cond

    # --- scalar tail: up to 7 remaining doubles (also covers m < 4) ---
.LtailS:
    cmpq    %r8, %rsi
    jae     .Lreduce
.Lsloop:
    vmovsd  (%r12,%rsi), %xmm0
    vmovsd  (%rbp,%rsi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    addq    $8, %rsi
    cmpq    %r8, %rsi
    jb      .Lsloop

    # --- horizontal reduction of ymm3 and ymm4, add scalar tail ---
.Lreduce:
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3  # lanes [a0+a2, a1+a3]
    vhaddpd %xmm3, %xmm3, %xmm3  # both lanes = full 4-lane sum
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3  # dot = vector sums + scalar tail

    # --- final update of C[i][j]: beta*C + alpha*dot ---
    vmulsd  %xmm15, %xmm3, %xmm3 # alpha * dot
    vmovsd  (%rdi), %xmm5        # C[i][j]
    vmulsd  %xmm14, %xmm5, %xmm5 # beta * C[i][j]
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi)        # store back (lower triangle only)

    addq    $8, %rdi             # next C column
    addq    %r8, %rbp            # next A row j
    incq    %r15
    cmpq    %r14, %r15           # j <= i ?
    jbe     .Lj_loop

    incq    %r14
    cmpq    %rax, %r14           # i < n ?
    jb      .Li_loop

    vzeroupper                   # clear upper YMM lanes before returning
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   syrk, .-syrk
