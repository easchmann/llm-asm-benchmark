# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64, GNU as, AT&T syntax. AVX/AVX2 only (no AVX-512, no FMA).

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
    subq    $40, %rsp               # 6 pushes + 40 => rsp 16-byte aligned

    # Callee-saved register assignment
    movq    %rdi, %rbx              # rbx = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A
    movq    %rcx, %r14              # r14 = x
    movq    %r8,  %r15              # r15 = y
    movq    %r9,  %rbp              # rbp = tmp

    # Precompute loop counts (n never changes)
    movq    %r12, %rax
    shrq    $3, %rax
    movq    %rax, (%rsp)            # c8  = n >> 3      (8-double blocks, phase 1)
    movq    %r12, %rax
    andq    $3, %rax
    movq    %rax, 8(%rsp)           # c1  = n & 3       (scalar tail, phase 1)
    movq    %r12, %rax
    shrq    $2, %rax
    movq    %rax, 16(%rsp)          # cj  = n >> 2      (4-double blocks, phase 2 / zeroing)
    movq    %r12, %rax
    andq    $3, %rax
    movq    %rax, 24(%rsp)          # ct  = n & 3       (scalar tail, phase 2 / zeroing)

# ===================== Phase 1: tmp[i] = dot(A row i, x) =====================
    xorl    %r10d, %r10d            # i = 0
.Lp1_row:
    cmpq    %rbx, %r10
    jge     .Lp1_done

    # row pointer p = A + i*n (in doubles); byte offset i*n*8 (64-bit math)
    movq    %r10, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rdi       # rdi = moving pointer into A row
    movq    %r14, %rsi              # rsi = moving pointer into x

    vxorpd  %xmm0, %xmm0, %xmm0     # acc0 (zeroes full ymm0)
    vxorpd  %xmm1, %xmm1, %xmm1     # acc1
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar-tail accumulator

    # (a) 8-double main loop: two independent accumulators
    movq    (%rsp), %rcx
    testq   %rcx, %rcx
    jz      .Lp1_c4
1:
    vmovupd (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vmulpd  (%rsi), %ymm2, %ymm2
    vmulpd  32(%rsi), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rdi
    addq    $64, %rsi
    dec     %rcx
    jnz     1b

    # (b) one 4-double block iff (n & 7) >= 4
.Lp1_c4:
    testq   $4, %r12
    jz      .Lp1_tail
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi

    # (c) scalar tail, 0..3 elements
.Lp1_tail:
    movq    8(%rsp), %rcx
    testq   %rcx, %rcx
    jz      .Lp1_reduce
2:
    vmovsd  (%rdi), %xmm5
    vmulsd  (%rsi), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $8, %rdi
    addq    $8, %rsi
    dec     %rcx
    jnz     2b

    # Horizontal reduction.
    # ymm0 = {a0,a1,a2,a3}.  Extract high 128 bits, add lane-wise,
    # then a 128-bit vhaddpd lane0 = (a1+a3)+(a0+a2) = full sum.
    # (vhaddpd applied twice to the same ymm would double-count
    #  one pair, so it must not be used here.)
.Lp1_reduce:
    vextractf128 $0x1, %ymm0, %xmm2
    vaddpd   %xmm2, %xmm0, %xmm0    # {a0+a2, a1+a3}
    vhaddpd  %xmm0, %xmm0, %xmm0    # lane0 = total0
    vextractf128 $0x1, %ymm1, %xmm2
    vaddpd   %xmm2, %xmm1, %xmm1
    vhaddpd  %xmm1, %xmm1, %xmm1    # lane0 = total1
    vaddsd  %xmm1, %xmm0, %xmm0     # total0 + total1
    vaddsd  %xmm4, %xmm0, %xmm0     # + scalar tail
    vmovsd  %xmm0, (%rbp,%r10,8)    # tmp[i] = result

    incq    %r10
    jmp     .Lp1_row
.Lp1_done:

# ===================== Phase 2 step 1: zero y[0..n-1] =====================
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm3, %xmm3, %xmm3
    movq    %r15, %rdi
    movq    16(%rsp), %rcx          # cj blocks of 4 doubles
    testq   %rcx, %rcx
    jz      .Lz_tail
3:
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    dec     %rcx
    jnz     3b
.Lz_tail:
    movq    24(%rsp), %rcx          # ct scalar doubles
    testq   %rcx, %rcx
    jz      .Lp2_rows
4:
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    dec     %rcx
    jnz     4b

# ============ Phase 2 step 2: y[j] += A[i][j] * tmp[i], per row ============
.Lp2_rows:
    xorl    %r10d, %r10d            # i = 0
.Lp2_row:
    cmpq    %rbx, %r10
    jge     .Lp2_done

    movq    %r10, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rdi       # row pointer into A
    vbroadcastsd (%rbp,%r10,8), %ymm0   # all lanes = tmp[i]  (AVX2 broadcast)
    movq    %r15, %rsi              # moving pointer into y

    # main loop over 4-double blocks
    movq    16(%rsp), %rcx
    testq   %rcx, %rcx
    jz      .Lp2_scalar
5:
    vmovupd (%rdi), %ymm1           # A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # * tmp[i]
    vmovupd (%rsi), %ymm2           # y[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    dec     %rcx
    jnz     5b

    # scalar tail, 0..3 elements
.Lp2_scalar:
    movq    24(%rsp), %rcx
    testq   %rcx, %rcx
    jz      .Lp2_next
6:
    vmovsd  (%rdi), %xmm1           # A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1     # * tmp[i] (lane 0 of xmm0)
    vaddsd  (%rsi), %xmm1, %xmm1    # + y[j]
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    dec     %rcx
    jnz     6b

.Lp2_next:
    incq    %r10
    jmp     .Lp2_row
.Lp2_done:

    vzeroupper                      # clean dirty upper ymm halves for legacy-SSE callers
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.Lend_atax:
    .size atax, .Lend_atax - atax
