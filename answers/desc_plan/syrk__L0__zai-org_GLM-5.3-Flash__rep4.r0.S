# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for 0 <= j <= i < n:
#   C[i*n+j] = beta * C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
# Only the lower triangle (j <= i) of C is touched; upper triangle untouched.
#
# Strategy: j-outer / k-inner dot-product form. A[i][k] and A[j][k] are read
# with unit stride, and each C element is written exactly once, so masking is
# never needed. No FMA3 (separate CPU feature), only SSE2/AVX(V2) instructions.
#
# Register mapping (SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A):
#   rax  = n                  r13  = A base
#   rbx  = C row ptr          r12  = A row-i ptr
#   rbp  = A row-j ptr        rdi  = current C element ptr
#   r14  = i, r15 = j         rsi  = k byte offset (scratch)
#   rcx  = k-loop limit (scratch)
#   xmm15 = alpha, xmm14 = beta
#   ymm3/ymm4 = two vector dot accumulators (latency hiding)
#   xmm6 = scalar-tail accumulator, xmm5/xmm2/xmm0/xmm1 = scratch
#
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    vmovaps xmm15, xmm0         # alpha
    vmovaps xmm14, xmm1         # beta
    mov     r13, rcx            # A base pointer
    mov     rax, rdi            # n
    lea     r8,  [rsi*8]        # r8  = m*8  (A row stride in bytes)
    lea     r9,  [rax*8]        # r9  = n*8  (C row stride in bytes)
    mov     rbx, rdx
    sub     rbx, r9             # C row ptr, pre-decremented (becomes C + i*n*8)
    mov     r12, r13
    sub     r12, r8             # A row-i ptr, pre-decremented (becomes A + i*m*8)
    xor     r14d, r14d          # i = 0

.Li_loop:
    add     rbx, r9             # rbx = C + i*n*8
    add     r12, r8             # r12 = A + i*m*8
    mov     rbp, r13
    sub     rbp, r8             # A row-j ptr, pre-decremented (becomes A + j*m*8)
    mov     rdi, rbx            # C element pointer starts at row beginning
    xor     r15d, r15d          # j = 0

.Lj_loop:
    vpxor   xmm3, xmm3, xmm3    # zero vector accumulator 1 (clears full ymm3)
    vpxor   xmm4, xmm4, xmm4    # zero vector accumulator 2 (clears full ymm4)
    vpxor   xmm6, xmm6, xmm6    # zero scalar tail accumulator
    xor     esi, esi            # k byte offset = 0

    # --- vector pass, unrolled x2: loop while off <= m*8 - 64 ---
    mov     rcx, r8
    sub     rcx, 64
    jc      .Ltail1             # m*8 < 64: no room for a 2x block
.Lvec2:
    vmovupd ymm0, [r12+rsi]     # A[i][k..k+3]
    vmovupd ymm1, [rbp+rsi]     # A[j][k..k+3]
    vmulpd  ymm2, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmovupd ymm0, [r12+rsi+32]  # A[i][k+4..k+7]
    vmovupd ymm1, [rbp+rsi+32]  # A[j][k+4..k+7]
    vmulpd  ymm2, ymm0, ymm1
    vaddpd  ymm4, ymm4, ymm2
    add     rsi, 64
    cmp     rsi, rcx
    jbe     .Lvec2

    # --- vector pass, single block: loop while off <= m*8 - 32 ---
.Ltail1:
    mov     rcx, r8
    sub     rcx, 32
    jc      .LtailS             # m*8 < 32: vector loop never runs
.Lv1cond:
    cmp     rsi, rcx
    ja      .LtailS
.Lvec1:
    vmovupd ymm0, [r12+rsi]
    vmovupd ymm1, [rbp+rsi]
    vmulpd  ymm2, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    add     rsi, 32
    jmp     .Lv1cond

    # --- scalar tail: up to 7 remaining doubles (also covers m < 4) ---
.LtailS:
    cmp     rsi, r8
    jae     .Lreduce
.Lsloop:
    vmovsd  xmm0, [r12+rsi]
    vmovsd  xmm1, [rbp+rsi]
    vmulsd  xmm0, xmm0, xmm1
    vaddsd  xmm6, xmm6, xmm0
    add     rsi, 8
    cmp     rsi, r8
    jb      .Lsloop

    # --- horizontal reduction of ymm3 and ymm4, add scalar tail ---
.Lreduce:
    vextractf128 xmm5, ymm3, 1
    vaddpd  xmm3, xmm3, xmm5    # [a0+a2, a1+a3]
    vhaddpd xmm3, xmm3, xmm3    # both lanes = full 4-lane sum
    vextractf128 xmm5, ymm4, 1
    vaddpd  xmm4, xmm4, xmm5
    vhaddpd xmm4, xmm4, xmm4
    vaddsd  xmm3, xmm3, xmm4
    vaddsd  xmm3, xmm3, xmm6    # dot = vector sums + scalar tail

    # --- final update of C[i][j]: beta*C + alpha*dot ---
    vmulsd  xmm3, xmm3, xmm15   # alpha * dot
    vmovsd  xmm5, [rdi]         # C[i][j]
    vmulsd  xmm5, xmm5, xmm14   # beta * C[i][j]
    vaddsd  xmm5, xmm5, xmm3
    vmovsd  [rdi], xmm5

    add     rdi, 8              # next C column
    add     rbp, r8             # next A row j
    inc     r15
    cmp     r15, r14            # j <= i ?
    jbe     .Lj_loop

    inc     r14
    cmp     r14, rax            # i < n ?
    jb      .Li_loop

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size   syrk, .-syrk
