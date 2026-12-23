# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower triangular, row-major L).
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses SSE2 + AVX (no AVX-512, no FMA).
#
# Register map:
#   rbx = n
#   rbp = row stride in bytes (n * 8)
#   r12 = x base pointer
#   r13 = current y pointer (advanced 8 bytes per row)
#   r14 = row index i
#   r15 = pointer to start of current row of L
#   r8  = running pointer into current L row
#   r9  = running pointer into x (lockstep with r8)
#   r10 = remaining element count k for current row (k = i+1)
#   ymm4..ymm7 = vector accumulators, xmm2 = scalar/tail accumulator

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rdi, %rbp
    shl     $3, %rbp                # rbp = n * 8 (row stride bytes)
    mov     %rsi, %r15              # r15 = &L[0][0]
    mov     %rdx, %r12              # r12 = x
    mov     %rcx, %r13              # r13 = y
    xor     %r14d, %r14d            # i = 0

.Lrow:
    lea     1(%r14), %r10           # k = i + 1 (elements in this row's dot product)
    mov     %r15, %r8               # r8 = &L[i][0]
    mov     %r12, %r9               # r9 = &x[0]

    vpxor   %xmm4, %xmm4, %xmm4     # zero vector accumulators (also clears upper 128 bits)
    vpxor   %xmm5, %xmm5, %xmm5
    vpxor   %xmm6, %xmm6, %xmm6
    vpxor   %xmm7, %xmm7, %xmm7
    vpxor   %xmm2, %xmm2, %xmm2     # SSE tail accumulator (zero if unused)

    # ---- Tier 1: 4-way unrolled AVX, 16 doubles per iteration ----
    cmp     $16, %r10
    jl      .Ltier2
.Lt1:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm4

    vmovupd 32(%r8), %ymm0
    vmovupd 32(%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm5

    vmovupd 64(%r8), %ymm0
    vmovupd 64(%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm0, %ymm6

    vmovupd 96(%r8), %ymm0
    vmovupd 96(%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm0, %ymm7

    add     $128, %r8
    add     $128, %r9
    sub     $16, %r10
    cmp     $16, %r10
    jge     .Lt1

    # ---- Tier 2: single AVX vector, 4 doubles per iteration ----
.Ltier2:
    cmp     $4, %r10
    jl      .Ltier3
.Lt2:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm4
    add     $32, %r8
    add     $32, %r9
    sub     $4, %r10
    cmp     $4, %r10
    jge     .Lt2

    # ---- Tier 3: SSE2, 2 doubles per iteration ----
.Ltier3:
    cmp     $2, %r10
    jl      .Ltier4
.Lt3:
    movupd  (%r8), %xmm0
    movupd  (%r9), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm2            # accumulate the two products
    add     $16, %r8
    add     $16, %r9
    sub     $2, %r10
    cmp     $2, %r10
    jge     .Lt3

    # ---- Tier 4: scalar tail of 1 element ----
.Ltier4:
    test    %r10, %r10
    jz      .Lrow_done
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2

.Lrow_done:
    # ---- Reduce the four vector accumulators to one scalar ----
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0     # low half + high half of ymm4
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: both doubles summed into low lane

    # Reduce the SSE tail accumulator (zero if unused) into xmm0's low lane.
    # xmm2 = {t_even, t_odd}: total tail sum.
    vpsrldq $8, %xmm2, %xmm1        # xmm1 = {t_odd, 0}   (SSE2 shift works on xmm regs)
    vaddsd  %xmm1, %xmm2, %xmm2     # xmm2 low lane = t_even + t_odd
    vaddsd  %xmm2, %xmm0, %xmm0     # add SSE tail partial (zero if unused)

    vmovsd  %xmm0, (%r13)           # store y[i]

    inc     %r14
    add     $8, %r13
    add     %rbp, %r15              # advance to next row of L
    cmp     %rbx, %r14
    jl      .Lrow

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmv, .-trmv
