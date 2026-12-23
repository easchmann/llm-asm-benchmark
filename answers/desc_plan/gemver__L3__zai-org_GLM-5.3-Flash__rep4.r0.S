# gemver — x86-64 GNU assembler, AT&T syntax, System V ABI.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x += beta * A^T * y + z   (done as x+=z, then per-row axpy:
#          x[i] += (beta*y[j]) * A[j][i], which is unit-stride everywhere)
# Phase 3: w += alpha * A * x        (one contiguous dot product per row)

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               # local slots: [%rsp]=alpha, [%rsp+8]=beta

    vmovsd  %xmm0, (%rsp)           # save alpha as double
    vmovsd  %xmm1, 8(%rsp)          # save beta as double

# Argument mapping
    movq    %rdi, %r15              # r15 = n
    movq    %rsi, %rsi              # rsi = A (kept for all phases)
    movq    %rdx, %rbx              # rbx = u1 (phase 1)
    movq    %rcx, %r13              # r13 = v1 (phase 1)
    movq    %r8,  %r12              # r12 = u2 (phase 1)
    movq    %r9,  %r14              # r14 = v2 (phase 1)
    movq    %r15, %rbp
    shlq    $3, %rbp                # rbp = n*8 = row stride of A in bytes

# ---------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------------
    movq    %rsi, %r10              # r10 = current A row base
    movq    %r15, %r11              # row counter
.Lp1_row:
    vbroadcastsd (%rbx), %ymm6      # ymm6 = u1[i]
    vbroadcastsd (%r12), %ymm7      # ymm7 = u2[i]
    addq    $8, %rbx
    addq    $8, %r12
    movq    %r10, %rcx              # rcx = A row cursor
    movq    %r13, %rax              # rax = v1 cursor
    movq    %r14, %rdx              # rdx = v2 cursor
    movq    %r15, %r8
    andq    $-4, %r8
    leaq    (%rcx,%r8,8), %r8       # r8 = end of 4-wide part of this row
.Lp1_main:
    cmpq    %r8, %rcx
    jae     .Lp1_t2
    vmovupd (%rcx), %ymm0           # A[i][j..j+3]
    vmulpd  (%rax), %ymm6, %ymm1    # u1[i]*v1[j..j+3]
    vmulpd  (%rdx), %ymm7, %ymm2    # u2[i]*v2[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    addq    $32, %rax
    addq    $32, %rdx
    jmp     .Lp1_main
.Lp1_t2:
    testq   $2, %r15
    je      .Lp1_t1
    vmovupd (%rcx), %xmm0
    vmulpd  (%rax), %xmm6, %xmm1
    vmulpd  (%rdx), %xmm7, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rcx)
    addq    $16, %rcx
    addq    $16, %rax
    addq    $16, %rdx
.Lp1_t1:
    testq   $1, %r15
    je      .Lp1_next
    vmulsd  (%rax), %xmm6, %xmm1    # u1[i]*v1[j]
    vmulsd  (%rdx), %xmm7, %xmm2    # u2[i]*v2[j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rcx), %xmm1, %xmm1    # + A[j]
    vmovsd  %xmm1, (%rcx)
.Lp1_next:
    addq    %rbp, %r10              # next A row
    decq    %r11
    jnz     .Lp1_row

# ---------------------------------------------------------------------
# Phase 2: x += beta * A^T * y + z
# ---------------------------------------------------------------------
    movq    80(%rsp), %rbx          # rbx = x  (stack arg offsets are +64)
    movq    88(%rsp), %r12          # r12 = y
    movq    96(%rsp), %r13          # r13 = z
    movq    72(%rsp), %r14          # r14 = w (kept for phase 3)

# --- x[i] += z[i]
    movq    %rbx, %rax              # x cursor
    movq    %r13, %rdx              # z cursor
    movq    %r15, %r8
    andq    $-4, %r8
    leaq    (%rbx,%r8,8), %r8       # end of 4-wide part
.Lxz_main:
    cmpq    %r8, %rax
    jae     .Lxz_t2
    vmovupd (%rax), %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    jmp     .Lxz_main
.Lxz_t2:
    testq   $2, %r15
    je      .Lxz_t1
    vmovupd (%rax), %xmm0
    vaddpd  (%rdx), %xmm0, %xmm0
    vmovupd %xmm0, (%rax)
    addq    $16, %rax
    addq    $16, %rdx
.Lxz_t1:
    testq   $1, %r15
    je      .Lxz_done
    vmovsd  (%rax), %xmm0
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
.Lxz_done:

# --- n axpy passes: x[i] += (beta*y[j]) * A[j][i]
    movq    %rsi, %r10              # r10 = current A row base
    movq    %r15, %r13
    andq    $-4, %r13
    leaq    (%rbx,%r13,8), %r13     # r13 = x + 8*(n & ~3)  (x-loop end)
    movq    %r15, %r11              # pass counter
.Lap_row:
    vmovsd  (%r12), %xmm4           # y[j]
    vmulsd  8(%rsp), %xmm4, %xmm4   # beta * y[j]
    vbroadcastsd %xmm4, %ymm5       # ymm5 = beta*y[j] in all lanes
    movq    %rbx, %rax              # x cursor (reset each pass)
    movq    %r10, %rcx              # A row cursor
.Lap_main:
    cmpq    %r13, %rax
    jae     .Lap_t2
    vmulpd  (%rcx), %ymm5, %ymm0    # beta*y[j] * A[j][i..i+3]
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    jmp     .Lap_main
.Lap_t2:
    testq   $2, %r15
    je      .Lap_t1
    vmulpd  (%rcx), %xmm5, %xmm0
    vaddpd  (%rax), %xmm0, %xmm0
    vmovupd %xmm0, (%rax)
    addq    $16, %rcx
    addq    $16, %rax
.Lap_t1:
    testq   $1, %r15
    je      .Lap_next
    vmulsd  (%rcx), %xmm5, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
.Lap_next:
    addq    %rbp, %r10              # next A row
    addq    $8, %r12                # next y element
    decq    %r11
    jnz     .Lap_row

# ---------------------------------------------------------------------
# Phase 3: w[i] += alpha * dot(A_row_i, x)
# ---------------------------------------------------------------------
    movq    %r14, %r9               # r9 = w cursor
    movq    %r15, %r13
    andq    $-8, %r13
    leaq    (%rbx,%r13,8), %r13     # r13 = x + 8*(n & ~7)  (pair-loop end)
    movq    %rsi, %r10              # r10 = current A row base
    movq    %r15, %r11              # row counter
.Ldot_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B (2 independent chains)
    movq    %r10, %rcx              # A row cursor
    movq    %rbx, %rax              # x cursor
.Ldot_main:
    cmpq    %r13, %rax
    jae     .Ldot_comb
    vmovupd (%rax), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm2
    vmulpd  32(%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $64, %rax
    addq    $64, %rcx
    jmp     .Ldot_main
.Ldot_comb:
# leftover full 4-block (fixed vs. plan: it must be accumulated into the
# YMM accumulator before the horizontal reduction, not handled by the
# 2-wide tail, since the tail only has 2 lanes)
    testq   $4, %r15
    je      .Ldot_comb2
    vmovupd (%rcx), %ymm2
    vmulpd  (%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
.Ldot_comb2:
    vaddpd  %ymm1, %ymm0, %ymm0     # merge the two chains
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = {a2, a3}
    vaddpd  %xmm2, %xmm0, %xmm2     # xmm2 = {a0+a2, a1+a3}
# leftover 2-block: added lane-wise *before* vhaddpd, so that
# vhaddpd folds it correctly into the grand total
    testq   $2, %r15
    je      .Ldot_t1
    vmovupd (%rcx), %xmm3
    vmulpd  (%rax), %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    addq    $16, %rax
    addq    $16, %rcx
.Ldot_t1:
    vhaddpd %xmm2, %xmm2, %xmm2     # both lanes = full 4-wide total
# leftover scalar: folded into the (duplicated) low lane
    testq   $1, %r15
    je      .Ldot_fin
    vmovsd  (%rcx), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ldot_fin:
    vmulsd  (%rsp), %xmm2, %xmm2    # *= alpha
    vmovsd  (%r9), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # += w[i]
    vmovsd  %xmm2, (%r9)
    addq    $8, %r9
    addq    %rbp, %r10              # next A row
    decq    %r11
    jnz     .Ldot_row

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemver, .-gemver
