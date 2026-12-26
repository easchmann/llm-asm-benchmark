# gemver — x86-64 GNU assembly (AT&T), System V ABI.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# 1) A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
# 2) x[i]     += beta * (A^T y)[i] + z[i]    (A = updated A)
# 3) w[i]     += alpha * (A x)[i]            (x = updated x)

    .text
    .globl  gemver
    .p2align 4
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    #   rbx  = n
    #   r12  = n*8 (row stride in bytes)
    #   r13  = A
    #   r14  = x
    #   r15  = y
    #   xmm15 = alpha (live through phase 3)
    #   xmm8  = beta (live through phase 2b)
    # Stack args (after push rbp / mov rbp,rsp):
    #   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
    vmovapd %xmm0, %xmm15              # alpha
    vmovapd %xmm1, %xmm8               # beta
    movq    %rdi, %rbx                 # n
    movq    %rbx, %r12
    shlq    $3, %r12                   # r12 = n*8
    movq    %rsi, %r13                 # A
    movq    24(%rbp), %r14             # x
    movq    32(%rbp), %r15             # y

# ------------------------------------------------------------------
# Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
# On entry: rdx = u1, rcx = v1, r8 = u2, r9 = v2
    xorl    %r10d, %r10d               # i = 0
    movq    %r13, %r11                 # r11 = row base = A
.Lp1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm0 # u1[i] * 4
    vbroadcastsd (%r8,%r10,8),  %ymm1 # u2[i] * 4
    xorl    %esi, %esi                 # j = 0
    movq    %rbx, %rax
    shrq    $2, %rax                   # vector iterations = n>>2
    testq   %rax, %rax
    jz      .Lp1_vtail
.Lp1_vloop:
    vmovupd (%r11,%rsi,8), %ymm2
    vfmadd231pd (%rcx,%rsi,8), %ymm0, %ymm2   # += u1[i]*v1[j..]
    vfmadd231pd (%r9,%rsi,8),  %ymm1, %ymm2   # += u2[i]*v2[j..]
    vmovupd %ymm2, (%r11,%rsi,8)
    addq    $4, %rsi
    subq    $1, %rax
    jnz     .Lp1_vloop
.Lp1_vtail:
    cmpq    %rbx, %rsi                 # rsi == n & ~3 here
    jae     .Lp1_next
.Lp1_tail:
    movsd   (%rdx,%r10,8), %xmm0
    mulsd   (%rcx,%rsi,8), %xmm0
    addsd   (%r11,%rsi,8), %xmm0
    movsd   (%r8,%r10,8),  %xmm1
    mulsd   (%r9,%rsi,8),  %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    cmpq    %rbx, %rsi
    jb      .Lp1_tail
.Lp1_next:
    incq    %r10
    addq    %r12, %r11
    cmpq    %rbx, %r10
    jb      .Lp1_row

# ------------------------------------------------------------------
# Phase 2a: x[i] += z[i]
# ------------------------------------------------------------------
    movq    40(%rbp), %rsi             # z
    xorl    %r10d, %r10d               # i = 0
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2a_vtail
.Lp2a_vloop:
    vmovupd (%r14,%r10,8), %ymm2
    vaddpd  (%rsi,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10,8)
    addq    $4, %r10
    subq    $1, %rax
    jnz     .Lp2a_vloop
.Lp2a_vtail:
    cmpq    %rbx, %r10
    jae     .Lp2b_start
.Lp2a_tail:
    movsd   (%r14,%r10,8), %xmm2
    addsd   (%rsi,%r10,8), %xmm2
    movsd   %xmm2, (%r14,%r10,8)
    incq    %r10
    cmpq    %rbx, %r10
    jb      .Lp2a_tail

# ------------------------------------------------------------------
# Phase 2b: x[i] += beta * y[j] * A[j*n+i]  (accumulate beta*A^T*y into x)
# ------------------------------------------------------------------
.Lp2b_start:
    vbroadcastsd %xmm8, %ymm1          # beta * 4 (kept for all rows)
    xorl    %r10d, %r10d               # j = 0
    movq    %r13, %r8                  # r8 = row j of A
.Lp2b_row:
    vbroadcastsd (%r15,%r10,8), %ymm0 # y[j] * 4
    vmulpd  %ymm1, %ymm0, %ymm0        # beta * y[j]
    xorl    %esi, %esi                 # i = 0
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2b_vtail
.Lp2b_vloop:
    vmovupd (%r14,%rsi,8), %ymm2
    vfmadd231pd (%r8,%rsi,8), %ymm0, %ymm2   # x[i..] += (beta*y[j])*A[j][i..]
    vmovupd %ymm2, (%r14,%rsi,8)
    addq    $4, %rsi
    subq    $1, %rax
    jnz     .Lp2b_vloop
.Lp2b_vtail:
    cmpq    %rbx, %rsi
    jae     .Lp2b_next
.Lp2b_tail:
    movsd   (%r8,%rsi,8),  %xmm2
    mulsd   %xmm0, %xmm2              # A[j*n+i] * (beta*y[j])
    addsd   (%r14,%rsi,8), %xmm2      # + x[i]
    movsd   %xmm2, (%r14,%rsi,8)
    incq    %rsi
    cmpq    %rbx, %rsi
    jb      .Lp2b_tail
.Lp2b_next:
    incq    %r10
    addq    %r12, %r8
    cmpq    %rbx, %r10
    jb      .Lp2b_row

# ------------------------------------------------------------------
# Phase 3: w[i] += alpha * sum_j A[i*n+j] * x[j]   (x = updated x)
# ------------------------------------------------------------------
    movq    16(%rbp), %r9              # w
    xorl    %r10d, %r10d               # i = 0
    movq    %r13, %r8                  # r8 = row i of A
.Lp3_row:
    vxorpd  %ymm4, %ymm4, %ymm4        # vector accumulator = 0
    xorl    %esi, %esi                 # j = 0
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3_vtail
.Lp3_vloop:
    vmovupd (%r14,%rsi,8), %ymm2
    vfmadd231pd (%r8,%rsi,8), %ymm2, %ymm4    # acc += A[i][j..]*x[j..]
    addq    $4, %rsi
    subq    $1, %rax
    jnz     .Lp3_vloop
.Lp3_vtail:
    # horizontal reduction: sum the 4 lanes of acc into low lane of xmm5
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5        # lanes: (a2+a0, a3+a1)
    vhaddpd %xmm5, %xmm5, %xmm5        # low lane = full 4-wide sum
    vmovapd %xmm5, %xmm6               # scalar accumulator (0 when n < 4)
    cmpq    %rbx, %rsi
    jae     .Lp3_update
.Lp3_scalartail:
    movsd   (%r8,%rsi,8),  %xmm2
    mulsd   (%r14,%rsi,8), %xmm2       # A[i][j]*x[j]
    addsd   %xmm2, %xmm6
    incq    %rsi
    cmpq    %rbx, %rsi
    jb      .Lp3_scalartail
.Lp3_update:
    mulsd   %xmm15, %xmm6              # * alpha
    addsd   (%r9,%r10,8), %xmm6        # + w[i]
    movsd   %xmm6, (%r9,%r10,8)
    incq    %r10
    addq    %r12, %r8
    cmpq    %rbx, %r10
    jb      .Lp3_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
