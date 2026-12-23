# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V AMD64, GNU assembler, AT&T syntax.
# AVX (256-bit) only; no AVX-512, no FMA assumption.

    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments into callee-saved registers.
    movq    %rdi, %rbx          # RBX = m
    movq    %rsi, %rbp          # RBP = n
    movq    %rdx, %r12          # R12 = A
    movq    %rcx, %r13          # R13 = x
    movq    %r8,  %r14          # R14 = y
    movq    %r9,  %r15          # R15 = tmp

# ------------------------------------------------------------------
# Phase 1: zero y[0..n-1]
# ------------------------------------------------------------------
    vpxor   %ymm1, %ymm1, %ymm1     # YMM1 = 0.0 x4
    movq    %r14, %rdx              # RDX = y pointer
    movq    %rbp, %r8
    shrq    $2, %r8                 # R8 = VC = n / 4
    testq   %r8, %r8
    je      .Lz_tail
.Lz_vec:
    vmovupd %ymm1, (%rdx)
    addq    $32, %rdx
    decq    %r8
    jnz     .Lz_vec
.Lz_tail:
    movq    %rbp, %r8
    andq    $3, %r8                 # R8 = TAIL = n % 4
    testq   %r8, %r8
    je      .Lp2
.Lz_t:
    vmovsd  %xmm1, (%rdx)           # store scalar 0.0
    addq    $8, %rdx
    decq    %r8
    jnz     .Lz_t

# ------------------------------------------------------------------
# Phase 2: tmp[i] = sum_j A[i][j] * x[j]
# RAX walks A row-by-row (exactly 8n bytes advance per row).
# R9 walks tmp. RCX = x pointer, reset per row.
# ------------------------------------------------------------------
.Lp2:
    movq    %r12, %rax              # RAX = A row pointer
    movq    %r15, %r9               # R9  = tmp pointer
    movq    %rbx, %rdi              # RDI = m (outer counter)
.Lp2_outer:
    movq    %r13, %rcx              # RCX = x pointer
    vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator
    vpxor   %xmm2, %xmm2, %xmm2     # scalar tail accumulator

    movq    %rbp, %rsi
    shrq    $2, %rsi                # RSI = VC
    testq   %rsi, %rsi
    je      .Lp2_tail
.Lp2_vec:
    vmovupd (%rax), %ymm1
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rsi
    jnz     .Lp2_vec
.Lp2_tail:
    movq    %rbp, %rsi
    andq    $3, %rsi                # RSI = TAIL
    testq   %rsi, %rsi
    je      .Lp2_store
.Lp2_t:
    vmovsd  (%rax), %xmm3
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rsi
    jnz     .Lp2_t
.Lp2_store:
    # Reduce the four lanes of YMM0 plus the scalar tail to one double.
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0     # lane0 = a0+a1, lane1 = a2+a3
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = a0+a1+a2+a3
    vaddsd  %xmm2, %xmm0, %xmm0     # add scalar tail sum
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9                 # advance tmp
    # RAX has advanced by exactly VC*32 + TAIL*8 = 8n bytes,
    # so it already points at the start of the next row.
    decq    %rdi
    jnz     .Lp2_outer

# ------------------------------------------------------------------
# Phase 3: y[j] += A[i][j] * tmp[i]
# ------------------------------------------------------------------
.Lp3:
    movq    %r12, %rax              # RAX = A row pointer
    movq    %r15, %r9               # R9  = tmp pointer
    movq    %rbx, %rdi              # RDI = m (outer counter)
.Lp3_outer:
    vbroadcastsd (%r9), %ymm4       # YMM4 = tmp[i] broadcast to all lanes
    movq    %r14, %rdx              # RDX = y pointer (reset per row)

    movq    %rbp, %rsi
    shrq    $2, %rsi                # RSI = VC
    testq   %rsi, %rsi
    je      .Lp3_tail
.Lp3_vec:
    vmovupd (%rdx), %ymm5
    vmovupd (%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6     # A row * tmp[i]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx)
    addq    $32, %rdx
    addq    $32, %rax
    decq    %rsi
    jnz     .Lp3_vec
.Lp3_tail:
    movq    %rbp, %rsi
    andq    $3, %rsi                # RSI = TAIL
    testq   %rsi, %rsi
    je      .Lp3_next
.Lp3_t:
    vmovsd  (%rdx), %xmm5
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6     # low lane of YMM4 holds tmp[i]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rsi
    jnz     .Lp3_t
.Lp3_next:
    addq    $8, %r9                 # next tmp element
    decq    %rdi
    jnz     .Lp3_outer

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size atax, .-atax
