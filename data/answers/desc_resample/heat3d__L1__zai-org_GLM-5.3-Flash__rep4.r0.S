# ----------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)   (System V x86-64)
#
#   repeat tsteps times:
#     B[i][j][k] = A[i][j][k]
#                + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#                + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#                + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
#     A[i][j][k] = same expression with A and B swapped
#
# Only interior points 1 <= i,j,k <= n-2 are written; array boundaries of A
# and B are never touched.  Requires AVX (256-bit SSE/AVX1 only, no AVX-512).
# ----------------------------------------------------------------------------
    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4

# ---------------------------------------------------------------------------
# HEAT_KERNEL src, dst : one full sweep
#   dst[i][j][k] = stencil(src), for 1 <= i,j,k <= m  (m = n-2)
#
# Register usage (set up by heat3d):
#   %rbp = m                %r10 = m-3 (last 4-wide vector start)
#   %rdi = n*8 (j stride)   %r8  = n*n*8 (i stride), bytes
#   %ymm14 = {2.0,...}      %ymm15 = {0.125,...}
#   %src / %dst = base pointers of source / destination array
# Clobbers: rax rcx rdx rsi rdi r8 r9 r12 r13 r14 r15, ymm0-ymm6
# Preserves rbx, rbp, r10, ymm14, ymm15.
# ---------------------------------------------------------------------------
    .macro HEAT_KERNEL src, dst
    movq    $1, %r14                    # i = 1
.Li_\@:
    # r12 = &src[i][1][0], r13 = &dst[i][1][0]
    movq    %r14, %rax
    imulq   %r8, %rax
    leaq    (\src,%rax), %r12
    addq    %rdi, %r12
    leaq    (\dst,%rax), %r13
    addq    %rdi, %r13
    movq    $1, %r15                    # j = 1
.Lj_\@:
    movq    $1, %rcx                    # k = 1
    .p2align 4
.Lkv_\@:
    cmpq    %r10, %rcx                  # k <= m-3 ?
    jg      .Lkt_\@

    # ---- vector body: 4 k-values at a time ----
    vmovupd (%r12,%rcx,8), %ymm0        # ymm0 = c   = src[k..k+3]
    vmulpd  %ymm14, %ymm0, %ymm3        # ymm3 = 2*c
    vmovupd -8(%r12,%rcx,8), %ymm1      # ymm1 = src[k-1..k+2]  (k axis, m1)
    vmovupd 8(%r12,%rcx,8), %ymm2       # ymm2 = src[k+1..k+4]  (k axis, p1)

    # i-axis term
    leaq    (%r12,%r8), %r9             # i+1 row
    vmovupd (%r9,%rcx,8), %ymm4         # ip
    subq    %r8, %r9
    subq    %r8, %r9
    vmovupd (%r9,%rcx,8), %ymm5         # im
    vsubpd  %ymm3, %ymm4, %ymm4         # ip - 2c
    vaddpd  %ymm5, %ymm4, %ymm4         #      + im
    vmulpd  %ymm15, %ymm4, %ymm4        # t_i = 0.125 * (...)
    vaddpd  %ymm0, %ymm4, %ymm6         # r = c + t_i

    # j-axis term
    leaq    (%r12,%rdi), %r9            # j+1 row
    vmovupd (%r9,%rcx,8), %ymm4         # jp
    subq    %rdi, %r9
    subq    %rdi, %r9
    vmovupd (%r9,%rcx,8), %ymm5         # jm
    vsubpd  %ymm3, %ymm4, %ymm4         # jp - 2c
    vaddpd  %ymm5, %ymm4, %ymm4         #      + jm
    vmulpd  %ymm15, %ymm4, %ymm4        # t_j
    vaddpd  %ymm4, %ymm6, %ymm6         # r += t_j

    # k-axis term
    vsubpd  %ymm3, %ymm2, %ymm2         # kp - 2c
    vaddpd  %ymm1, %ymm2, %ymm2         #      + km
    vmulpd  %ymm15, %ymm2, %ymm2        # t_k
    vaddpd  %ymm2, %ymm6, %ymm6         # r += t_k

    vmovupd %ymm6, (%r13,%rcx,8)        # store dst[k..k+3]
    addq    $4, %rcx
    cmpq    %r10, %rcx
    jle     .Lkv_\@

.Lkt_\@:
    cmpq    %rbp, %rcx                  # k <= m ?
    ja      .Ljn_\@

    # ---- scalar tail ----
.Lks_\@:
    vmovsd  (%r12,%rcx,8), %xmm0        # xmm0 = c
    vmulsd  %xmm14, %xmm0, %xmm3        # 2c

    # i-axis term
    leaq    (%r12,%r8), %r9
    vmovsd  (%r9,%rcx,8), %xmm1         # ip
    subq    %r8, %r9
    subq    %r8, %r9
    vmovsd  (%r9,%rcx,8), %xmm2         # im
    vsubsd  %xmm3, %xmm1, %xmm1         # ip - 2c
    vaddsd  %xmm2, %xmm1, %xmm1         #      + im
    vmulsd  %xmm15, %xmm1, %xmm1        # t_i
    vaddsd  %xmm1, %xmm0, %xmm4         # r = c + t_i

    # j-axis term
    leaq    (%r12,%rdi), %r9
    vmovsd  (%r9,%rcx,8), %xmm1         # jp
    subq    %rdi, %r9
    subq    %rdi, %r9
    vmovsd  (%r9,%rcx,8), %xmm2         # jm
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        # t_j
    vaddsd  %xmm1, %xmm4, %xmm4         # r += t_j

    # k-axis term
    vmovsd  -8(%r12,%rcx,8), %xmm1      # km
    vmovsd  8(%r12,%rcx,8), %xmm2       # kp
    vsubsd  %xmm3, %xmm2, %xmm2         # kp - 2c
    vaddsd  %xmm1, %xmm2, %xmm2         #      + km
    vmulsd  %xmm15, %xmm2, %xmm2        # t_k
    vaddsd  %xmm2, %xmm4, %xmm4         # r += t_k

    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %rbp, %rcx
    jbe     .Lks_\@

.Ljn_\@:
    addq    %rdi, %r12                  # next j
    addq    %rdi, %r13
    incq    %r15
    cmpq    %rbp, %r15
    jbe     .Lj_\@
    incq    %r14                        # next i
    cmpq    %rbp, %r14
    jbe     .Li_\@
    .endm

# ---------------------------------------------------------------------------
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %rbx                  # rbx = tsteps
    movq    %rsi, %rbp
    subq    $2, %rbp                    # rbp = m = n - 2
    leaq    -3(%rbp), %r10              # r10 = m - 3 (last 4-wide start)

    movq    %rsi, %rdi
    shlq    $3, %rdi                    # rdi = n*8  (j stride, bytes)
    movq    %rdi, %r8
    imulq   %rsi, %r8                   # r8  = n*n*8 (i stride, bytes)

    vbroadcastsd .LCtwo(%rip), %ymm14   # {2.0 x4}
    vbroadcastsd .LC125(%rip), %ymm15   # {0.125 x4}

    movq    %rdx, %rsi                  # rsi = A
    movq    %rcx, %rdx                  # rdx = B

.Ltstep:
    HEAT_KERNEL %rsi, %rdx              # B <- stencil(A)
    HEAT_KERNEL %rdx, %rsi              # A <- stencil(B)
    decq    %rbx
    jnz     .Ltstep

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

# ---------------------------------------------------------------------------
    .section .rodata
    .align 8
.LCtwo:
    .double 2.0
.LC125:
    .double 0.125
