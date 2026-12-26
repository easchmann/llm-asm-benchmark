# ---------------------------------------------------------------------------
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes, in order:
#   1. A = A + u1*v1^T + u2*v2^T
#   2. x = x + beta * A^T * y + z      (using the updated A)
#   3. w = w + alpha * A * x           (using the updated A)
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses SSE2/AVX (256-bit vector ops, no FMA, no AVX-512).
# ---------------------------------------------------------------------------
    .text
    .globl gemver
    .type  gemver, @function

gemver:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $56, %rsp

    # ---- stack frame (rsp relative) ----
    #   0(%rsp)  : alpha          (local)
    #   8(%rsp)  : beta           (local)
    #  16(%rsp)  : w  base        (local)
    #  24(%rsp)  : x  base        (local)
    #  32(%rsp)  : y  base        (local)
    #  40(%rsp)  : z  base        (local)
    # 104(%rsp)  : return address
    # 112(%rsp)  : w   (7th arg)
    # 120(%rsp)  : x   (8th arg)
    # 128(%rsp)  : y   (9th arg)
    # 136(%rsp)  : z   (10th arg)

    vmovsd %xmm0, 0(%rsp)            # save alpha
    vmovsd %xmm1, 8(%rsp)            # save beta

    mov    112(%rsp), %rbx
    mov    %rbx, 16(%rsp)            # w base
    mov    120(%rsp), %r13
    mov    %r13, 24(%rsp)            # x base
    mov    128(%rsp), %rax
    mov    %rax, 32(%rsp)            # y base
    mov    136(%rsp), %rax
    mov    %rax, 40(%rsp)            # z base

    mov    %rdi, %r15                # r15 = n
    mov    %rsi, %r14                # r14 = A

# ===========================================================================
# Step 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ===========================================================================
    mov    %r9,  %rbx                # rbx = v2 base      (r9 held v2)
    mov    %rcx, %r12                # r12 = v1 base      (rcx held v1)
    mov    %rdx, %r9                 # r9  = u1 running pointer
    mov    %r8,  %r11                # r11 = u2 running pointer
    mov    %r14, %r8                 # r8  = current row base (A + i*n)

    mov    %r15, %rcx
    and    $-4, %rcx                 # n rounded down to multiple of 4
    lea    (%r12,%rcx,8), %r13       # r13 = v1 main-loop limit
    xor    %esi, %esi                # i = 0
.Louter1:
    vbroadcastsd (%r9), %ymm2        # u1[i]
    vbroadcastsd (%r11), %ymm3       # u2[i]
    mov    %r12, %rdi                # v1 inner pointer
    mov    %rbx, %rcx                # v2 inner pointer
    mov    %r8,  %r10                # A inner pointer
    mov    %r15, %rdx
    and    $3, %rdx                  # number of tail elements (0..3)
.Lmain1:
    cmp    %r13, %rdi
    jae    .Ltail1
    vmovupd (%rdi), %ymm0            # v1[j..j+3]
    vmovupd (%rcx), %ymm1            # v2[j..j+3]
    vmulpd %ymm2, %ymm0, %ymm0       # u1[i]*v1[j..]
    vmulpd %ymm3, %ymm1, %ymm1       # u2[i]*v2[j..]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0      # + A[i][j..]
    vmovupd %ymm0, (%r10)
    add    $32, %rdi
    add    $32, %rcx
    add    $32, %r10
    jmp    .Lmain1
.Ltail1:
    test   %rdx, %rdx
    jz     .Lnext1
.Lt1loop:
    vmovsd (%rdi), %xmm0             # v1[j]
    vmulsd %xmm2, %xmm0, %xmm0       # * u1[i]
    vmovsd (%rcx), %xmm1             # v2[j]
    vmulsd %xmm3, %xmm1, %xmm1       # * u2[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0      # + A[i][j]
    vmovsd %xmm0, (%r10)
    add    $8, %rdi
    add    $8, %rcx
    add    $8, %r10
    dec    %rdx
    jnz    .Lt1loop
.Lnext1:
    add    $8, %r9                   # u1++
    add    $8, %r11                  # u2++
    mov    %r15, %rax
    shl    $3, %rax                  # 8*n
    add    %rax, %r8                 # next row of A
    inc    %rsi
    cmp    %r15, %rsi
    jb     .Louter1

# ===========================================================================
# Step 2:  x[i] += beta * sum_j A[j][i]*y[j]  +  z[i]
#       (first add z, then accumulate beta*y[j]*A[j][i] column-wise so the
#        inner loop runs over contiguous memory)
# ===========================================================================
    # ---- x += z ----
    mov    40(%rsp), %rax            # rax = z pointer
    mov    24(%rsp), %r13            # r13 = x base
    mov    %r13, %rdi                # rdi = x pointer
    mov    %r15, %rdx
    and    $3, %rdx
    mov    %r15, %rcx
    and    $-4, %rcx
    lea    (%r13,%rcx,8), %rcx       # main-loop limit
.Lzmain:
    cmp    %rcx, %rdi
    jae    .Lztail
    vmovupd (%rdi), %ymm0
    vaddpd (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    add    $32, %rax
    jmp    .Lzmain
.Lztail:
    test   %rdx, %rdx
    jz     .Lzdone
.Lztloop:
    vmovsd (%rdi), %xmm0
    vaddsd (%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add    $8, %rdi
    add    $8, %rax
    dec    %rdx
    jnz    .Lztloop
.Lzdone:

    # ---- x += beta * A^T y ----
    mov    32(%rsp), %rax            # rax = y running pointer
    lea    (%rax,%r15,8), %r12       # r12 = y end (outer-loop limit)
    mov    %r14, %r8                 # r8  = current row base of A
    mov    %r15, %rcx
    and    $-4, %rcx
    lea    (%r13,%rcx,8), %rbx       # rbx = x main-loop limit (reused in step 3)
    vbroadcastsd 8(%rsp), %ymm3      # ymm3 = beta (kept across inner loops)
    xor    %esi, %esi                # j = 0
.Louter2:
    vbroadcastsd (%rax), %ymm2       # y[j]
    vmulpd %ymm3, %ymm2, %ymm2       # s = beta*y[j]
    mov    %r13, %rdi                # x inner pointer
    mov    %r8,  %r10                # A[j][*] inner pointer
    mov    %r15, %rdx
    and    $3, %rdx
.Lmain2:
    cmp    %rbx, %rdi
    jae    .Ltail2
    vmulpd (%r10), %ymm2, %ymm1      # s * A[j][i..]
    vaddpd (%rdi), %ymm1, %ymm1      # + x[i..]
    vmovupd %ymm1, (%rdi)
    add    $32, %rdi
    add    $32, %r10
    jmp    .Lmain2
.Ltail2:
    test   %rdx, %rdx
    jz     .Lnext2
.Lt2loop:
    vmulsd (%r10), %xmm2, %xmm0      # lane0 of ymm2 = beta*y[j] ; * A[j][i]
    vaddsd (%rdi), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add    $8, %r10
    add    $8, %rdi
    dec    %rdx
    jnz    .Lt2loop
.Lnext2:
    add    $8, %rax                  # y++
    mov    %r15, %rcx
    shl    $3, %rcx                  # 8*n
    add    %rcx, %r8                 # next row of A
    inc    %rsi
    cmp    %r15, %rsi
    jb     .Louter2

# ===========================================================================
# Step 3:  w[i] += alpha * sum_j A[i][j]*x[j]
# ===========================================================================
    mov    16(%rsp), %r11            # r11 = w running pointer
    mov    %r14, %r8                 # r8  = current row base of A
    xor    %esi, %esi                # i = 0
.Louter3:
    vxorpd %ymm0, %ymm0, %ymm0       # vector dot-product accumulator
    vpxor  %xmm4, %xmm4, %xmm4       # scalar tail accumulator (zeroed EVERY
                                     # row: when n%4==0 the tail loop never
                                     # runs, so it must not hold stale data)
    mov    %r13, %rdi                # x inner pointer
    mov    %r8,  %r10                # A[i][*] inner pointer
    mov    %r15, %rdx
    and    $3, %rdx
.Lmain3:
    cmp    %rbx, %rdi
    jae    .Ltail3
    vmovupd (%r10), %ymm1            # A[i][j..j+3]
    vmulpd (%rdi), %ymm1, %ymm2      # * x[j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %r10
    jmp    .Lmain3
.Ltail3:
    test   %rdx, %rdx
    jz     .Lhsum
.Lt3loop:
    vmovsd (%r10), %xmm2             # A[i][j]
    vmulsd (%rdi), %xmm2, %xmm2      # * x[j]
    vaddsd %xmm2, %xmm4, %xmm4
    add    $8, %r10
    add    $8, %rdi
    dec    %rdx
    jnz    .Lt3loop
.Lhsum:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c2, c3]
    vaddpd   %xmm0, %xmm1, %xmm1     # xmm1 = [c0+c2, c1+c3]
    vunpckhpd %xmm1, %xmm1, %xmm2    # xmm2 = [c1+c3, c1+c3]
    vaddsd   %xmm2, %xmm1, %xmm1     # total dot product
    vaddsd   %xmm4, %xmm1, %xmm1     # add tail contribution (0 if no tail)
    vmulsd   (%rsp), %xmm1, %xmm1    # * alpha
    vaddsd   (%r11), %xmm1, %xmm1    # + w[i]
    vmovsd   %xmm1, (%r11)
    add    $8, %r11
    mov    %r15, %rax
    shl    $3, %rax                  # 8*n
    add    %rax, %r8                 # next row of A
    inc    %rsi
    cmp    %r15, %rsi
    jb     .Louter3

    add    $56, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gemver, .-gemver
