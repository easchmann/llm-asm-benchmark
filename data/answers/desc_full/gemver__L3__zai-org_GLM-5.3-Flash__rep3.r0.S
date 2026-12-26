# gemver.S — GNU assembler, AT&T syntax, x86-64 System V
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[i]    += beta * sum_j A[j*n+i] * y[j] + z[i]   (A already updated)
# Phase 3: w[i]    += alpha * sum_j A[i*n+j] * x[j]         (x already updated)
#
# Only AVX (256-bit, no AVX-512) is used; FMA is not required.

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %rbp
    push   %rbx
    sub    $40, %rsp

    # Register map:
    #   rbx = n, rbp = w, r12 = x, r13 = y, r14 = z, r15 = scratch (row base)
    #   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 (kept while needed)
    # Stack slots:
    #   0(%rsp) = alpha, 8(%rsp) = beta, 16(%rsp) = scratch
    # Stack args (after 6 pushes + sub 40):
    #   w = 96(%rsp), x = 104(%rsp), y = 112(%rsp), z = 120(%rsp)
    mov    %rdi, %rbx                   # n
    vmovsd %xmm0, (%rsp)                # spill alpha
    vmovsd %xmm1, 8(%rsp)               # spill beta
    mov    96(%rsp), %rbp               # w
    mov    104(%rsp), %r12              # x
    mov    112(%rsp), %r13              # y
    mov    120(%rsp), %r14              # z

# -----------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (row-wise, 4 doubles/iter)
# -----------------------------------------------------------------------
    xor    %r10d, %r10d                 # i = 0
    mov    %rsi, %r15                   # current row base of A
.Lp1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm0   # b1 = u1[i]
    vbroadcastsd (%r8,%r10,8),  %ymm1   # b2 = u2[i]
    mov    %rbx, %rdi
    and    $-4, %rdi                    # n4 = n & ~3
    xor    %eax, %eax                   # j = 0
.Lp1_vec:
    cmp    %rdi, %rax
    jae    .Lp1_tail
    vmovupd (%r15,%rax,8), %ymm2        # A row chunk
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm3 # b1 * v1[j..]
    vmulpd  (%r9,%rax,8),  %ymm1, %ymm4 # b2 * v2[j..]
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax,8)
    add    $4, %rax
    jmp    .Lp1_vec
.Lp1_tail:
    cmp    %rbx, %rax
    jae    .Lp1_next
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd (%rcx,%rax,8), %xmm0, %xmm3
    vmulsd (%r9,%rax,8),  %xmm1, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%rax,8)
    inc    %rax
    jmp    .Lp1_tail
.Lp1_next:
    lea    (%r15,%rbx,8), %r15          # next row base
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp1_row

# -----------------------------------------------------------------------
# Phase 2: x[i] += z[i] first, then add beta*y[j]*A[j*n+i] going row by row
#          over the updated A (implements x += beta * A^T * y + z)
# -----------------------------------------------------------------------
    mov    %rbx, %rdi
    and    $-4, %rdi
    xor    %eax, %eax
.Lp2z_vec:
    cmp    %rdi, %rax
    jae    .Lp2z_tail
    vmovupd (%r12,%rax,8), %ymm0
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0 # x[i] += z[i]
    vmovupd %ymm0, (%r12,%rax,8)
    add    $4, %rax
    jmp    .Lp2z_vec
.Lp2z_tail:
    cmp    %rbx, %rax
    jae    .Lp2_main
    vmovsd (%r12,%rax,8), %xmm0
    vaddsd (%r14,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)
    inc    %rax
    jmp    .Lp2z_tail

.Lp2_main:
    mov    %rsi, %r15                   # current row base of A
    xor    %r10d, %r10d                 # j = 0
.Lp2_row:
    vmovsd 8(%rsp), %xmm1               # beta
    vmulsd (%r13,%r10,8), %xmm1, %xmm1  # beta * y[j]
    vmovsd %xmm1, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm0        # broadcast beta*y[j]
    mov    %rbx, %rdi
    and    $-4, %rdi
    xor    %eax, %eax                   # i = 0
.Lp2_vec:
    cmp    %rdi, %rax
    jae    .Lp2_tail
    vmovupd (%r12,%rax,8), %ymm2        # x chunk
    vmulpd  (%r15,%rax,8), %ymm0, %ymm3 # (beta*y[j]) * A[j][i..]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    add    $4, %rax
    jmp    .Lp2_vec
.Lp2_tail:
    cmp    %rbx, %rax
    jae    .Lp2_next
    vmovsd (%r12,%rax,8), %xmm2
    vmulsd (%r15,%rax,8), %xmm0, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)
    inc    %rax
    jmp    .Lp2_tail
.Lp2_next:
    lea    (%r15,%rbx,8), %r15
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp2_row

# -----------------------------------------------------------------------
# Phase 3: w[i] += alpha * sum_j A[i*n+j] * x[j]   (row-wise dot product)
# -----------------------------------------------------------------------
    mov    %rsi, %r15                   # current row base of A
    xor    %r10d, %r10d                 # i = 0
.Lp3_row:
    vxorpd %xmm2, %xmm2, %xmm2          # vector lanes accumulator
    vxorpd %xmm5, %xmm5, %xmm5          # scalar tail accumulator
    mov    %rbx, %rdi
    and    $-4, %rdi
    xor    %eax, %eax                   # j = 0
.Lp3_vec:
    cmp    %rdi, %rax
    jae    .Lp3_tail
    vmovupd (%r12,%rax,8), %ymm3        # x chunk
    vmulpd  (%r15,%rax,8), %ymm3, %ymm3 # * A row chunk
    vaddpd  %ymm3, %ymm2, %ymm2
    add    $4, %rax
    jmp    .Lp3_vec
.Lp3_tail:
    cmp    %rbx, %rax
    jae    .Lp3_red
    vmovsd (%r12,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    inc    %rax
    jmp    .Lp3_tail
.Lp3_red:
    vextractf128 $1, %ymm2, %xmm3       # horizontal reduction
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2         # include scalar tail part
    vmulsd  (%rsp), %xmm2, %xmm2        # * alpha
    vaddsd  (%rbp,%r10,8), %xmm2, %xmm2 # += w[i]
    vmovsd  %xmm2, (%rbp,%r10,8)
    lea    (%r15,%rbx,8), %r15
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp3_row

    add    $40, %rsp
    pop    %rbx
    pop    %rbp
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    ret

    .size gemver, .-gemver
