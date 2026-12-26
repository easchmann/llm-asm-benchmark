# gemver -- x86-64, GNU assembler (AT&T syntax), System V ABI.
# Uses only AVX/SSE instructions; no FMA3, no AVX-512, no calls.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    # Save callee-saved registers first.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack argument slots measured *now* (rsp = entry-48):
    #   56(%rsp) = w      (entry rsp + 8)
    #   64(%rsp) = x      (entry rsp + 16)
    #   72(%rsp) = y      (entry rsp + 24)
    #   80(%rsp) = z      (entry rsp + 32)
    movq    56(%rsp), %r14          # r14 = w
    movq    64(%rsp), %r12          # r12 = x
    movq    72(%rsp), %r13          # r13 = y
    movq    80(%rsp), %r15          # r15 = z

    subq    $24, %rsp               # frame: alpha at (%rsp), beta at 8(%rsp)
    vmovsd  %xmm0, (%rsp)           # save alpha
    vmovsd  %xmm1, 8(%rsp)          # save beta

    # Register map (persistent):
    #   r10 = n, r11 = nvec4 = n & ~3, rbp = A base (never corrupted),
    #   rbx = running A pointer, r12 = x, r13 = y, r14 = w, r15 = z.
    movq    %rdi, %r10              # n
    movq    %rsi, %rbp              # A base (saved for every phase)
    movq    %rsi, %rbx              # running A pointer (phase 1)
    movq    %r10, %r11
    andq    $-4, %r11               # nvec4 = n - (n mod 4)

    # Incoming volatile regs still live here:
    #   rdx = u1, rcx = v1, r8 = u2, r9 = v2 (phase 1 only)

# ---------------------------------------------------------------------------
# PHASE 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rbx = row base of A (advanced by 8*n per i), rcx = v1, r9 = v2,
#   rdx = u1 (+8 per i), r8 = u2 (+8 per i), rax = i counter,
#   rsi = vector j index, rdi = scalar tail j index.
#   ymm2 = u1[i] broadcast, ymm3 = u2[i] broadcast.
# ---------------------------------------------------------------------------
    xorl    %eax, %eax              # i = 0
.Lp1_outer:
    vmovsd  (%rdx), %xmm2           # u1[i]
    addq    $8, %rdx
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r8), %xmm3            # u2[i]
    addq    $8, %r8
    vbroadcastsd %xmm3, %ymm3
    xorl    %esi, %esi
    cmpq    %r11, %rsi
    jae     .Lp1_tail
.Lp1_vec:
    vmovupd (%rbx,%rsi,8), %ymm0            # A[i][j..j+3]
    vmulpd  (%rcx,%rsi,8), %ymm2, %ymm1     # u1[i]*v1[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r9,%rsi,8),  %ymm3, %ymm1     # u2[i]*v2[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rsi,8)
    addq    $4, %rsi
    cmpq    %r11, %rsi
    jb      .Lp1_vec
.Lp1_tail:
    movq    %r11, %rdi              # j = nvec4
.Lp1_tail_loop:
    cmpq    %r10, %rdi
    jae     .Lp1_next
    vmulsd  (%rcx,%rdi,8), %xmm2, %ymm1     # u1[i]*v1[j] (low lane)
    vmulsd  (%r9,%rdi,8),  %xmm3, %xmm5     # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rbx,%rdi,8), %xmm1, %xmm0     # A[i][j] + ...
    vmovsd  %xmm0, (%rbx,%rdi,8)
    incq    %rdi
    jmp     .Lp1_tail_loop
.Lp1_next:
    leaq    (%rbx,%r10,8), %rbx     # advance row pointer by 8*n bytes
    incq    %rax
    cmpq    %r10, %rax
    jb      .Lp1_outer

# ---------------------------------------------------------------------------
# PHASE 2: x[i] += beta * sum_j A[j*n+i] * y[j]
#   Vectorized across i in chunks of 4 (column access of A).
#   rbx = A base (reloaded from rbp!), r8 = running row base (advances 8*n
#   per j), r12 = x, r13 = y, rcx = chunk byte offset (8*e), rsi = j counter,
#   rdx = limit (nvec4*8 bytes).  ymm2 = beta broadcast, ymm0 = accumulator,
#   ymm1/ymm3 = temps.  Scalar tail: i = nvec4 .. n-1.
# ---------------------------------------------------------------------------
    movq    %rbp, %rbx              # restore A base (rbx ran off the end in phase 1)
    vmovsd  8(%rsp), %xmm3          # beta
    vbroadcastsd %xmm3, %ymm2
    movq    %r11, %rdx
    shlq    $3, %rdx                # nvec4*8 bytes
    xorl    %ecx, %ecx              # chunk byte offset = 0
.Lp2_chunk:
    cmpq    %rdx, %rcx
    jae     .Lp2_tail
    vmovupd (%r12,%rcx), %ymm0      # x[e..e+3]
    movq    %rbx, %r8               # row base of A for j = 0
    xorl    %esi, %esi              # j = 0
.Lp2_inner:
    vmovupd (%r8,%rcx), %ymm3       # A[j*n + e .. e+3]
    vmovsd  (%r13,%rsi,8), %xmm1    # y[j]
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm3, %ymm3     # A * y[j]
    vmulpd  %ymm2, %ymm3, %ymm3     # * beta
    vaddpd  %ymm3, %ymm0, %ymm0
    leaq    (%r8,%r10,8), %r8       # advance A row base by 8*n
    incq    %rsi
    cmpq    %r10, %rsi
    jb      .Lp2_inner
    vmovupd %ymm0, (%r12,%rcx)
    addq    $32, %rcx
    jmp     .Lp2_chunk
.Lp2_tail:
    movq    %r11, %rsi              # i = nvec4
.Lp2_tail_outer:
    cmpq    %r10, %rsi
    jae     .Lp2_done
    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0
    movq    %rbx, %r8               # A base (row j = 0)
    xorl    %ecx, %ecx              # j = 0
.Lp2_tail_j:
    vmovsd  (%r13,%rcx,8), %xmm1    # y[j]
    vmulsd  (%r8,%rsi,8), %xmm1, %xmm1  # y[j]*A[j*n+i]
    vmulsd  %xmm2, %xmm1, %xmm1     # * beta
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    leaq    (%r8,%r10,8), %r8       # next row of A
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp2_tail_j
    vaddsd  (%r12,%rsi,8), %xmm0, %xmm0 # + x[i]
    vmovsd  %xmm0, (%r12,%rsi,8)
    incq    %rsi
    jmp     .Lp2_tail_outer
.Lp2_done:

# ---------------------------------------------------------------------------
# PHASE 3: x[i] += z[i]
#   r12 = x, r15 = z, rcx = chunk byte offset, rdx = limit (nvec4*8),
#   rsi = scalar tail index.
# ---------------------------------------------------------------------------
    movq    %r11, %rdx
    shlq    $3, %rdx
    xorl    %ecx, %ecx
.Lp3_vec:
    cmpq    %rdx, %rcx
    jae     .Lp3_tail
    vmovupd (%r12,%rcx), %ymm0
    vaddpd  (%r15,%rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rcx)
    addq    $32, %rcx
    cmpq    %rdx, %rcx
    jb      .Lp3_vec
.Lp3_tail:
    movq    %r11, %rsi              # i = nvec4
.Lp3_tail_loop:
    cmpq    %r10, %rsi
    jae     .Lp3_done
    vmovsd  (%r12,%rsi,8), %xmm0    # x[i]
    vaddsd  (%r15,%rsi,8), %xmm0, %xmm0 # + z[i]
    vmovsd  %xmm0, (%r12,%rsi,8)
    incq    %rsi
    jmp     .Lp3_tail_loop
.Lp3_done:

# ---------------------------------------------------------------------------
# PHASE 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
#   Vectorized across j per fixed i.
#   rbx = A row base (start from A base again!, advances 8*n per i),
#   r12 = x (fixed), r14 = w (+8 per i), rcx = i counter,
#   rsi = vector j index, rdi = scalar tail j index.
#   ymm0 = alpha broadcast, ymm1 = accumulator (lane 0 seeded with w[i],
#   lanes 1-3 zero), xmm4 = scalar tail accumulator.
# ---------------------------------------------------------------------------
    movq    %rbp, %rbx              # restore A base for phase 4
    vmovsd  (%rsp), %xmm3           # alpha
    vbroadcastsd %xmm3, %ymm0
    xorl    %ecx, %ecx              # i = 0
.Lp4_outer:
    vmovsd  (%r14), %xmm1           # acc lane0 = w[i]; upper bits zeroed by vmovsd
    xorl    %esi, %esi              # j = 0
    cmpq    %r11, %rsi
    jae     .Lp4_tail
.Lp4_vec:
    vmovupd (%rbx,%rsi,8), %ymm2    # A[i][j..j+3]
    vmulpd  (%r12,%rsi,8), %ymm2, %ymm2 # * x[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2     # * alpha
    vaddpd  %ymm2, %ymm1, %ymm1     # acc += ...
    addq    $4, %rsi
    cmpq    %r11, %rsi
    jb      .Lp4_vec
.Lp4_tail:
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar tail accumulator = 0
    movq    %r11, %rdi              # j = nvec4
.Lp4_tail_j:
    cmpq    %r10, %rdi
    jae     .Lp4_reduce
    vmulsd  (%rbx,%rdi,8), %xmm0, %xmm5  # alpha * A[i][j]
    vmulsd  (%r12,%rdi,8), %xmm5, %xmm5  # * x[j]
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rdi
    jmp     .Lp4_tail_j
.Lp4_reduce:
    # Horizontal sum of the vector accumulator plus the scalar tail.
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [a2, a3]
    vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3]
    vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 low lane = a1+a3
    vaddsd  %xmm3, %xmm2, %xmm2     # (a0+a2) + (a1+a3)
    vaddsd  %xmm4, %xmm2, %xmm2     # + scalar tail sum
    vmovsd  %xmm2, (%r14)           # w[i] = result
    addq    $8, %r14
    leaq    (%rbx,%r10,8), %rbx     # advance A row pointer by 8*n bytes
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp4_outer

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
