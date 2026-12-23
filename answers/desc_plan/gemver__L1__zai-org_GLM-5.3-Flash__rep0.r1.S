# gemver — x86-64, GNU assembler, AT&T syntax, System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer/pointer args: rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# Stack args (offsets relative to rsp at entry, i.e. incl. return address):
#   [rsp+8]  = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
# FP args: xmm0 = alpha, xmm1 = beta
#
# AVX/AVX2 only (VEX-encoded); no FMA, no AVX-512.

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                 # realign rsp to 16 bytes

    # Load the four stack-passed pointers (rsp now = entry rsp - 56)
    movq    64(%rsp), %r10           # r10 = w
    movq    72(%rsp), %r11           # r11 = x
    movq    80(%rsp), %rbx           # rbx = y
    movq    88(%rsp), %rbp           # rbp = z
    movq    %rsi, %r12               # r12 = A
    # rdi = n (kept for the whole function)

    # Scalar constants: ymm14 = alpha, ymm13 = beta (all lanes)
    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm13

    # Allocate temp t (n doubles) on the stack, size rounded up to 32 bytes
    leaq    0(,%rdi,8), %rax
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp

# ---------------------------------------------------------------------
# Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]      for all i, j
# ---------------------------------------------------------------------
    xorl    %r13d, %r13d             # i = 0
.L1_outer:
    movq    %r13, %rax
    imulq   %rdi, %rax               # i*n
    shlq    $3, %rax
    leaq    (%r12,%rax), %r14        # r14 = A row i base

    vmovsd  (%rdx,%r13,8), %xmm6     # u1[i]
    vbroadcastsd %xmm6, %ymm15
    vmovsd  (%r8,%r13,8), %xmm7      # u2[i]
    vbroadcastsd %xmm7, %ymm12

    movq    %rdi, %rax
    shrq    $2, %rax                 # nv = n >> 2 (full 4-element chunks)
    xorl    %r15d, %r15d             # byte offset
    testq   %rax, %rax
    jz      .L1_vskip
.L1_vec:
    vmovupd (%rcx,%r15), %ymm0       # v1[j..j+3]
    vmulpd  %ymm15, %ymm0, %ymm0     # u1[i]*v1[j]
    vmovupd (%r9,%r15), %ymm1        # v2[j..j+3]
    vmulpd  %ymm12, %ymm1, %ymm1     # u2[i]*v2[j]
    vmovupd (%r14,%r15), %ymm2       # A[i][j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm2      # A + u1[i]*v1[j]
    vaddpd  %ymm1, %ymm2, %ymm2      # ... + u2[i]*v2[j]
    vmovupd %ymm2, (%r14,%r15)
    addq    $32, %r15
    decq    %rax
    jnz     .L1_vec
.L1_vskip:
    # scalar tail: j = 4*nv .. n-1
    movq    %rdi, %rax
    andl    $3, %eax
    jz      .L1_next
    movq    %rdi, %r15
    andq    $-4, %r15
    shlq    $3, %r15                 # byte offset of first tail element
.L1_tail:
    vmovsd  (%rcx,%r15,1), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0      # u1[i]*v1[j]
    vmovsd  (%r9,%r15,1), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1      # u2[i]*v2[j]
    vmovsd  (%r14,%r15,1), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r15,1)
    addq    $8, %r15
    decq    %rax
    jnz     .L1_tail
.L1_next:
    incq    %r13
    cmpq    %rdi, %r13
    jl      .L1_outer

# ---------------------------------------------------------------------
# Zero the temp array t (n doubles)
# ---------------------------------------------------------------------
    movq    %rdi, %rax
    shrq    $2, %rax
    xorl    %r15d, %r15d             # byte offset (also the tail start offset)
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .Lz_vskip
.Lz_vec:
    vmovupd %ymm0, (%rsp,%r15)
    addq    $32, %r15
    decq    %rax
    jnz     .Lz_vec
.Lz_vskip:
    movq    %rdi, %rax
    andl    $3, %eax
    jz      .Lz_done
    vxorpd  %xmm0, %xmm0, %xmm0
.Lz_tail:
    vmovsd  %xmm0, (%rsp,%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .Lz_tail
.Lz_done:

# ---------------------------------------------------------------------
# Phase 2a:  t[i] = sum_j A[j][i]*y[j]
#            (row-oriented accumulation into the contiguous temp t)
# ---------------------------------------------------------------------
    xorl    %r13d, %r13d             # j = 0
.L2a_outer:
    movq    %r13, %rax
    imulq   %rdi, %rax               # j*n
    shlq    $3, %rax
    leaq    (%r12,%rax), %r14        # r14 = A row j base
    vmovsd  (%rbx,%r13,8), %xmm7     # y[j]
    vbroadcastsd %xmm7, %ymm15

    movq    %rdi, %rax
    shrq    $2, %rax
    xorl    %r15d, %r15d
    testq   %rax, %rax
    jz      .L2a_vskip
.L2a_vec:
    vmovupd (%r14,%r15), %ymm1       # A[j][i..i+3]
    vmulpd  %ymm15, %ymm1, %ymm1     # A[j][i]*y[j]
    vmovupd (%rsp,%r15), %ymm0       # t[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsp,%r15)
    addq    $32, %r15
    decq    %rax
    jnz     .L2a_vec
.L2a_vskip:
    # scalar tail: i = 4*nv .. n-1
    movq    %rdi, %rax
    andl    $3, %eax
    jz      .L2a_next
.L2a_tail:
    vmovsd  (%r14,%r15,1), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1      # A[j][i]*y[j]
    vaddsd  (%rsp,%r15,1), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsp,%r15,1)
    addq    $8, %r15
    decq    %rax
    jnz     .L2a_tail
.L2a_next:
    incq    %r13
    cmpq    %rdi, %r13
    jl      .L2a_outer

# ---------------------------------------------------------------------
# Phase 2b/2c:  x[i] = (x[i] + beta*t[i]) + z[i]
# ---------------------------------------------------------------------
    movq    %rdi, %rax
    shrq    $2, %rax
    xorl    %r15d, %r15d
    testq   %rax, %rax
    jz      .L2b_vskip
.L2b_vec:
    vmovupd (%rsp,%r15), %ymm0       # t[i..i+3]
    vmulpd  %ymm13, %ymm0, %ymm0     # beta*t
    vmovupd (%r11,%r15), %ymm1       # x
    vaddpd  %ymm0, %ymm1, %ymm1      # x + beta*t
    vaddpd  (%rbp,%r15), %ymm1, %ymm1  # ... + z
    vmovupd %ymm1, (%r11,%r15)
    addq    $32, %r15
    decq    %rax
    jnz     .L2b_vec
.L2b_vskip:
    movq    %rdi, %rax
    andl    $3, %eax
    jz      .L2b_done
.L2b_tail:
    vmovsd  (%rsp,%r15), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0     # beta*t[i]
    vaddsd  (%r11,%r15), %xmm0, %xmm0  # x + beta*t
    vaddsd  (%rbp,%r15), %xmm0, %xmm0  # ... + z
    vmovsd  %xmm0, (%r11,%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .L2b_tail
.L2b_done:

# ---------------------------------------------------------------------
# Phase 3:  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
# ---------------------------------------------------------------------
    xorl    %r13d, %r13d             # i = 0
.L3_outer:
    movq    %r13, %rax
    imulq   %rdi, %rax               # i*n
    shlq    $3, %rax
    leaq    (%r12,%rax), %r14        # r14 = A row i base

    vxorpd  %ymm2, %ymm2, %ymm2      # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3      # scalar tail accumulator

    movq    %rdi, %rax
    shrq    $2, %rax
    xorl    %r15d, %r15d
    testq   %rax, %rax
    jz      .L3_vskip
.L3_vec:
    vmovupd (%r14,%r15), %ymm0       # A[i][j..j+3]
    vmovupd (%r11,%r15), %ymm1       # x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2      # acc += A*x
    addq    $32, %r15
    decq    %rax
    jnz     .L3_vec
.L3_vskip:
    # scalar tail: j = 4*nv .. n-1
    movq    %rdi, %rax
    andl    $3, %eax
    jz      .L3_reduce
.L3_tail:
    vmovsd  (%r14,%r15), %xmm0       # A[i][j]
    vmulsd  (%r11,%r15), %xmm0, %xmm0  # * x[j]
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $8, %r15
    decq    %rax
    jnz     .L3_tail
.L3_reduce:
    # horizontal sum of ymm2 (4 lanes) into the low lane
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # both lanes = total sum
    vaddsd  %xmm3, %xmm0, %xmm0      # add tail sum
    vmulsd  %xmm14, %xmm0, %xmm0     # alpha * sum
    vaddsd  (%r10,%r13,8), %xmm0, %xmm0  # w[i] + alpha*sum
    vmovsd  %xmm0, (%r10,%r13,8)
    incq    %r13
    cmpq    %rdi, %r13
    jl      .L3_outer

# ---------------------------------------------------------------------
# Epilogue
# ---------------------------------------------------------------------
    leaq    0(,%rdi,8), %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp               # release temp block
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
