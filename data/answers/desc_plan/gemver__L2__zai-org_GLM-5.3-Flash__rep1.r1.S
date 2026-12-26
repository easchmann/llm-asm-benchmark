# gemver -- x86-64, GNU assembler, AT&T syntax, System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[i]    += beta*A[j][i]*y[j]  (accumulated over ascending j), then x += z
# Phase 3: w[i]    += alpha * (sum_j A[i][j]*x[j])
#
# NOTE: VMOVDDUP ymm, m256 is NOT a scalar broadcast (it yields [q0,q0,q2,q2]);
#       all scalar broadcasts use VBROADCASTSD (memory form = AVX1).

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp                  # 6 pushes + 8 keeps %rsp 16-byte aligned

    # --- argument unpacking ---
    # integer: rdi=n rsi=A rdx=u1 rcx=v1 r8=u2 r9=v2 ; xmm: xmm0=alpha xmm1=beta
    # stack args after prologue (entry rsp+8/+16/+24/+32 -> rsp+64/+72/+80/+88):
    mov    %rsi, %rbx                # rbx = A
    mov    64(%rsp), %r13            # r13 = w
    mov    72(%rsp), %r12            # r12 = x
    mov    80(%rsp), %r14            # r14 = y
    mov    88(%rsp), %r15            # r15 = z
    mov    %rdi, %rbp
    shl    $3, %rbp                  # rbp = n*8 (row stride in bytes)
    vmovapd %xmm0, %xmm6              # xmm6 = alpha
    vmovapd %xmm1, %xmm7              # xmm7 = beta

    # ================= PHASE 1: A += u1*v1^T + u2*v2^T =================
    # r11 = u1 ptr, r8 = u2 ptr, r10 = v1 base, r9 = v2 base
    # rdx = row counter, rax = A row ptr, rdi/rsi = v1/v2 ptrs, rcx = counter
    mov    %rdx, %r11                # u1
    mov    %rcx, %r10                # v1 base
    mov    %rdi, %rdx                # row counter = n
    mov    %rbx, %rax                # A row pointer
.Lp1row:
    vbroadcastsd (%r11), %ymm0        # ymm0 = u1[i] in ALL lanes (reads 8 bytes)
    add    $8, %r11
    vbroadcastsd (%r8), %ymm1         # ymm1 = u2[i] in ALL lanes
    add    $8, %r8
    mov    %r10, %rdi                # v1 pointer reset
    mov    %r9, %rsi                 # v2 pointer reset
    mov    %rbp, %rcx
    shr    $5, %rcx                  # rcx = n>>2 full 4-double blocks
    test   %rcx, %rcx
    je     .Lp1tail
.Lp1vec:
    vmovupd (%rdi), %ymm3             # v1[j..j+3]
    vmovupd (%rsi), %ymm4             # v2[j..j+3]
    vmovupd (%rax), %ymm2             # A[i][j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm5       # u1[i]*v1[j..]
    vmulpd  %ymm1, %ymm4, %ymm3       # u2[i]*v2[j..]
    vaddpd  %ymm3, %ymm5, %ymm5       # u1[i]*v1[j] + u2[i]*v2[j]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    add    $32, %rdi
    add    $32, %rsi
    add    $32, %rax
    dec    %rcx
    jnz    .Lp1vec
.Lp1tail:
    mov    %rbp, %rcx                # remainder bytes = (n & 3) * 8
    and    $24, %rcx
    je     .Lp1next
.Lp1st:
    vmovsd  (%rdi), %xmm3             # v1[j]
    vmulsd  %xmm0, %xmm3, %xmm3       # u1[i]*v1[j]  (low lane of ymm0 = u1[i])
    vmovsd  (%rsi), %xmm4             # v2[j]
    vmulsd  %xmm1, %xmm4, %xmm4       # u2[i]*v2[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  (%rax), %xmm2             # A[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %rax
    sub    $8, %rcx
    jnz    .Lp1st
.Lp1next:
    dec    %rdx                      # rax advanced exactly one row (rbp bytes)
    jnz    .Lp1row

    # ============ PHASE 2: x = x + beta*A^T*y, then x += z =============
    # Row-by-row over A (contiguous): x[i] += (beta*A[j][i])*y[j]
    vbroadcastsd %xmm7, %ymm15        # ymm15 = beta broadcast (AVX2 reg form)
    mov    %rbp, %rsi
    shr    $3, %rsi                  # row counter = n
    mov    %rbx, %rax                # A row pointer
    mov    %r14, %rdi                # y pointer
.Lp2row:
    vbroadcastsd (%rdi), %ymm0        # ymm0 = y[j] in all lanes (AVX1 mem form)
    add    $8, %rdi
    mov    %rbp, %rcx
    shr    $5, %rcx
    mov    %r12, %rdx                # x sweep pointer reset
    test   %rcx, %rcx
    je     .Lp2tail
.Lp2vec:
    vmovupd (%rax), %ymm1             # A[j][i..i+3]
    vmovupd (%rdx), %ymm2             # x[i..i+3]
    vmulpd  %ymm15, %ymm1, %ymm3      # beta*A[j][i]
    vmulpd  %ymm0, %ymm3, %ymm3       # (beta*A[j][i])*y[j]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add    $32, %rax
    add    $32, %rdx
    dec    %rcx
    jnz    .Lp2vec
.Lp2tail:
    mov    %rbp, %rcx
    and    $24, %rcx
    je     .Lp2next
.Lp2st:
    vmovsd  (%rax), %xmm3             # A[j][i]
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%rdx), %xmm2             # x[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    add    $8, %rax
    add    $8, %rdx
    sub    $8, %rcx
    jnz    .Lp2st
.Lp2next:
    dec    %rsi
    jnz    .Lp2row

    # final: x += z
    mov    %r12, %rdx
    mov    %r15, %r8
    mov    %rbp, %rcx
    shr    $5, %rcx
    test   %rcx, %rcx
    je     .LzTail
.LzVec:
    vmovupd (%rdx), %ymm2
    vmovupd (%r8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add    $32, %rdx
    add    $32, %r8
    dec    %rcx
    jnz    .LzVec
.LzTail:
    mov    %rbp, %rcx
    and    $24, %rcx
    je     .LzDone
.LzSt:
    vmovsd  (%rdx), %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    add    $8, %rdx
    add    $8, %r8
    sub    $8, %rcx
    jnz    .LzSt
.LzDone:

    # ============ PHASE 3: w = w + alpha*(A x) ============
    # Row-wise dot products. rax = A row ptr, rdx = x ptr, r8 = w ptr,
    # rsi = row counter, ymm5 = vector accum, xmm2 = tail accum, xmm6 = alpha
    mov    %rbp, %rsi
    shr    $3, %rsi                  # row counter = n
    mov    %rbx, %rax                # A row pointer
    mov    %r13, %r8                 # w pointer
.Lp3row:
    vxorpd %ymm5, %ymm5, %ymm5        # 4-lane dot accumulator
    mov    %rbp, %rcx
    shr    $5, %rcx
    mov    %r12, %rdx                # x pointer reset
    test   %rcx, %rcx
    je     .Lp3tail
.Lp3vec:
    vmovupd (%rax), %ymm1             # A[i][j..j+3]
    vmovupd (%rdx), %ymm2             # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm4       # A[i][j]*x[j]
    vaddpd  %ymm4, %ymm5, %ymm5
    add    $32, %rax
    add    $32, %rdx
    dec    %rcx
    jnz    .Lp3vec
.Lp3tail:
    vxorpd %xmm2, %xmm2, %xmm2        # scalar-tail accumulator
    mov    %rbp, %rcx
    and    $24, %rcx
    je     .Lp3red
.Lp3st:
    vmovsd  (%rax), %xmm3             # A[i][j]
    vmulsd  (%rdx), %xmm3, %xmm3      # A[i][j]*x[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    add    $8, %rax
    add    $8, %rdx
    sub    $8, %rcx
    jnz    .Lp3st
.Lp3red:
    vextractf128 $1, %ymm5, %xmm3     # [s2, s3]
    vaddpd  %xmm3, %xmm5, %xmm3       # [s0+s2, s1+s3]
    vhaddpd %xmm3, %xmm3, %xmm3       # total sum in lane 0
    vaddsd  %xmm2, %xmm3, %xmm3       # add scalar-tail partial
    vmulsd  %xmm6, %xmm3, %xmm3       # alpha * dot
    vmovsd  (%r8), %xmm4              # w[i]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)
    add    $8, %r8
    dec    %rsi                      # rax is already at the next row
    jnz    .Lp3row

    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size gemver, .-gemver
