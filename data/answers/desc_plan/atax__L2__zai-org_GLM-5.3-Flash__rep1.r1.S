# atax.S — y = A^T (A x) for row-major A (m x n)
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX/AVX2 (256-bit) with scalar (SSE2-compatible) tails.

    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
    movq    %rdi, %rbx              # m
    movq    %rsi, %r12              # n
    movq    %rdx, %r14              # A base
    movq    %r8,  %r15              # y base
    movq    %r9,  %rbp              # tmp base
    # %rcx keeps x base

    shlq    $3, %rbx                # m8 = m*8 (bytes)
    shlq    $3, %r12                # n8 = n*8 (row stride in bytes)
    movq    %rsi, %r11
    andq    $3, %r11                # tail element count = n & 3
    shrq    $2, %rsi                # n4 = (n/4)
    movq    %rsi, %r13
    shlq    $5, %r13                # n4b = (n/4)*4*8 bytes of full-vector part

# ------------------------------------------------------------------
# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
#   r10 = row pointer, r8 = i8 (row byte offset, also tmp offset)
# ------------------------------------------------------------------
    movq    %r14, %r10              # rowp = A
    xorl    %r8d, %r8d              # i8 = 0
.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    xorl    %esi, %esi              # j8 = 0
.Lp1_vec:
    cmpq    %r13, %rsi
    jae     .Lp1_tailset
    vmovupd (%r10,%rsi), %ymm1
    vmovupd (%rcx,%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = A-row * x-chunk
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    cmpq    %r13, %rsi
    jb      .Lp1_vec
.Lp1_tailset:
    movq    %r11, %rdx              # tail count
    testq   %rdx, %rdx
    jz      .Lp1_hred
    movq    %r13, %rsi              # tail elements at byte offset n4b
.Lp1_tl:
    vmovsd  (%r10,%rsi), %xmm1
    vmovsd  (%rcx,%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lp1_tl
.Lp1_hred:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # pair lanes
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2 = high lane (both operands equal)
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r8)       # tmp[i] = result
    addq    $8, %r8
    addq    %r12, %r10              # next row
    cmpq    %rbx, %r8               # i8 < m8 ?
    jb      .Lp1_row

# ------------------------------------------------------------------
# Phase 2a: zero y (length n)
# ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi
.Lz_vec:
    cmpq    %r13, %rsi
    jae     .Lz_tailset
    vmovupd %ymm0, (%r15,%rsi)
    addq    $32, %rsi
    cmpq    %r13, %rsi
    jb      .Lz_vec
.Lz_tailset:
    movq    %r11, %rdx
    testq   %rdx, %rdx
    jz      .L2b_setup
    movq    %r13, %rsi              # tail starts at byte offset n4b (FIX)
    vxorpd  %xmm1, %xmm1, %xmm1
.Lz_tl:
    vmovsd  %xmm1, (%r15,%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lz_tl

# ------------------------------------------------------------------
# Phase 2b: y += tmp[i] * row_i(A), grouped 4 rows at a time.
#   ymm0..3 = broadcast tmp values, rax/rdx/r8/r9 = row pointers,
#   r10 = g8 (group byte offset into tmp), rdi = group counter,
#   rcx = persistent tail count, rsi = column byte offset.
# ------------------------------------------------------------------
.L2b_setup:
    movq    %r11, %rcx              # persistent tail count
    movq    %rbx, %rdi
    shrq    $5, %rdi                # number of full 4-row groups = m/4
    testq   %rdi, %rdi
    jz      .L2b_leftover
    movq    %r14, %rax              # rowp0 = A
    leaq    (%rax,%r12), %rdx       # rowp1
    leaq    (%rax,%r12,2), %r8      # rowp2
    leaq    (%r8,%r12), %r9         # rowp3
    xorl    %r10d, %r10d            # g8 = 0
.L2b_group:
    # FIX: scalar load + vbroadcastsd so every lane holds tmp[i+k]
    vmovsd         (%rbp,%r10), %xmm0
    vbroadcastsd   %xmm0, %ymm0
    vmovsd       8(%rbp,%r10), %xmm1
    vbroadcastsd   %xmm1, %ymm1
    vmovsd      16(%rbp,%r10), %xmm2
    vbroadcastsd   %xmm2, %ymm2
    vmovsd      24(%rbp,%r10), %xmm3
    vbroadcastsd   %xmm3, %ymm3
    xorl    %esi, %esi
    cmpq    %r13, %rsi
    jae     .L2b_tailset
.L2b_vec:
    vmovupd (%r15,%rsi), %ymm4      # y chunk
    vmovupd (%rax,%rsi), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rdx,%rsi), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd (%r8,%rsi), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rsi), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rsi)
    addq    $32, %rsi
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %r8
    addq    $32, %r9
    cmpq    %r13, %rsi
    jb      .L2b_vec
.L2b_tailset:
    movq    %rcx, %r11
    testq   %r11, %r11
    jz      .L2b_adv
    xorl    %esi, %esi              # rows advanced by n4b already
.L2b_tl:
    vmovsd  (%rax,%rsi), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%r15,%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rsi)
    vmovsd  (%rdx,%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  (%r15,%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rsi)
    vmovsd  (%r8,%rsi), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r15,%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rsi)
    vmovsd  (%r9,%rsi), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  (%r15,%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rsi)
    addq    $8, %rsi
    decq    %r11
    jnz     .L2b_tl
.L2b_adv:
    addq    $32, %r10               # next group of tmp values
    leaq    (%rax,%r12,4), %rax     # rowps += 4*n8 - n4b
    subq    %r13, %rax
    leaq    (%rdx,%r12,4), %rdx
    subq    %r13, %rdx
    leaq    (%r8,%r12,4), %r8
    subq    %r13, %r8
    leaq    (%r9,%r12,4), %r9
    subq    %r13, %r9
    decq    %rdi
    jnz     .L2b_group

# ------------------------------------------------------------------
# Leftover rows (m % 4), one row at a time.
#   r10 = row pointer (fixed per row), rdx = i8, rax = bytes remaining
# ------------------------------------------------------------------
.L2b_leftover:
    movq    %rbx, %rax
    andq    $31, %rax               # leftover bytes = m8 & 31
    jz      .Ldone
    movq    %rbx, %rdx
    andq    $-32, %rdx              # i8 of first leftover row
    leaq    (%r14,%rdx), %r10       # rowp
.L2l_row:
    vmovsd  (%rbp,%rdx), %xmm0      # FIX: scalar load + broadcast of tmp[i]
    vbroadcastsd %xmm0, %ymm0
    xorl    %esi, %esi
    cmpq    %r13, %rsi
    jae     .L2l_tlset
.L2l_vec:
    vmovupd (%r15,%rsi), %ymm4
    vmovupd (%r10,%rsi), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rsi)
    addq    $32, %rsi
    cmpq    %r13, %rsi
    jb      .L2l_vec
.L2l_tlset:
    movq    %rcx, %r11
    testq   %r11, %r11
    jz      .L2l_adv
    movq    %r13, %rsi              # r10 is the fixed row base here
.L2l_tl:
    vmovsd  (%r10,%rsi), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  (%r15,%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rsi)
    addq    $8, %rsi
    decq    %r11
    jnz     .L2l_tl
.L2l_adv:
    addq    $8, %rdx                # next row
    addq    %r12, %r10
    subq    $8, %rax
    jnz     .L2l_row

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, .-atax
