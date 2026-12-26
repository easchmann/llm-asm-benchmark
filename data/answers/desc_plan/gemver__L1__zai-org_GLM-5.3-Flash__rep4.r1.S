    .text
    .globl gemver
    .type  gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
gemver:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

# Register setup (System V):
#   entry: rdi=n rsi=A rdx=u1 rcx=v1 r8=u2 r9=v2 xmm0=alpha xmm1=beta
#   stack (after 6 pushes): 56(%rsp)=w 64(%rsp)=x 72(%rsp)=y 80(%rsp)=z
    mov    %rdi, %rbx              # rbx = n
    mov    %rsi, %r12              # r12 = A
    mov    56(%rsp), %r14          # r14 = w
    mov    64(%rsp), %r13          # r13 = x
    mov    72(%rsp), %r15          # r15 = y
    mov    %r15, %r10              # r10 = y cursor (per-row)
    and    $-4, %rdi               # rdi = L = n & ~3 (vector loop limit)
    movapd %xmm0, %xmm3            # xmm3 = alpha
    movapd %xmm1, %xmm2            # xmm2 = beta
    mov    %r12, %rbp              # rbp = current A row pointer
    xor    %eax, %eax              # rax = row index i

# ---- Fused phase: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#                then x[k] += beta*y[i]*A_new[i][k] (row-wise accumulation of loop 2).
# NOTE: the vector loop must NOT touch xmm2 (beta) or xmm3 (alpha).
# The v2 product therefore reuses ymm0 instead of ymm2.
.Lfused_outer:
    vbroadcastsd (%rdx), %ymm5     # ymm5 = u1[i]
    vbroadcastsd (%r8), %ymm6      # ymm6 = u2[i]
    vmulsd (%r10), %xmm2, %xmm7    # xmm7 = beta*y[i]
    vbroadcastsd %xmm7, %ymm7      # ymm7 = beta*y[i]
    xor    %esi, %esi              # rsi = j
.Lfused_vec:
    cmp    %rdi, %rsi
    jae    .Lfused_tail
    # rank-2 update of A row (4 doubles)
    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0     # u1[i]*v1[j..j+3]
    vmovupd (%rbp,%rsi,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rsi,8), %ymm0     # reuse ymm0 (do not clobber beta in xmm2!)
    vmulpd %ymm6, %ymm0, %ymm0     # u2[i]*v2[j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rsi,8)   # store updated row
    # x[j..j+3] += beta*y[i]*A_new[i][j..j+3]
    vmulpd %ymm7, %ymm1, %ymm1
    vmovupd (%r13,%rsi,8), %ymm4
    vaddpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rsi,8)
    add    $4, %rsi
    jmp    .Lfused_vec
.Lfused_tail:                      # scalar tail: n mod 4 elements
    cmp    %rbx, %rsi
    jae    .Lfused_adv
    vmulsd (%rcx,%rsi,8), %xmm5, %xmm0     # u1[i]*v1[j]
    vaddsd (%rbp,%rsi,8), %xmm0, %xmm0     # + A[i][j]
    vmulsd (%r9,%rsi,8), %xmm6, %xmm1      # u2[i]*v2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rsi,8)            # store updated A[i][j]
    vmulsd %xmm7, %xmm0, %xmm0             # * beta*y[i]
    vaddsd (%r13,%rsi,8), %xmm0, %xmm0     # + x[j]
    vmovsd %xmm0, (%r13,%rsi,8)
    inc    %rsi
    cmp    %rbx, %rsi
    jb     .Lfused_tail
.Lfused_adv:
    add    $8, %rdx
    add    $8, %r8
    add    $8, %r10
    lea    (%rbp,%rbx,8), %rbp     # next row (row-major, 8*n bytes)
    inc    %rax
    cmp    %rbx, %rax
    jb     .Lfused_outer

# ---- Phase 3: x[i] += z[i]
    mov    80(%rsp), %rax          # rax = z
    xor    %esi, %esi
.Lp3_vec:
    cmp    %rdi, %rsi
    jae    .Lp3_tail
    vmovupd (%r13,%rsi,8), %ymm0
    vaddpd (%rax,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rsi,8)
    add    $4, %rsi
    jmp    .Lp3_vec
.Lp3_tail:
    cmp    %rbx, %rsi
    jae    .Lp3_done
    movsd  (%r13,%rsi,8), %xmm0
    vaddsd (%rax,%rsi,8), %xmm0, %xmm0
    movsd  %xmm0, (%r13,%rsi,8)
    inc    %rsi
    cmp    %rbx, %rsi
    jb     .Lp3_tail
.Lp3_done:

# ---- Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    mov    %rbx, %rdx
    and    $-8, %rdx               # limit for the 2x-unrolled vector loop (n & ~7)
    mov    %r12, %rbp
    xor    %eax, %eax              # rax = i
.Lp4_outer:
    vxorpd %ymm4, %ymm4, %ymm4     # vector accumulator #1
    vxorpd %ymm5, %ymm5, %ymm5     # vector accumulator #2
    vxorpd %xmm6, %xmm6, %xmm6     # scalar tail accumulator
    xor    %esi, %esi              # rsi = j
.Lp4_vec:                          # touches elements 0..(rdx-1) only
    cmp    %rdx, %rsi
    jae    .Lp4_tail
    vmovupd (%rbp,%rsi,8), %ymm0
    vmulpd (%r13,%rsi,8), %ymm0, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    vmovupd 32(%rbp,%rsi,8), %ymm0
    vmulpd 32(%r13,%rsi,8), %ymm0, %ymm0
    vaddpd %ymm0, %ymm5, %ymm5
    add    $8, %rsi
    jmp    .Lp4_vec
.Lp4_tail:                         # up to 7 scalar elements
    cmp    %rbx, %rsi
    jae    .Lp4_red
    vmovsd (%r13,%rsi,8), %xmm0
    vmulsd (%rbp,%rsi,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6
    inc    %rsi
    jmp    .Lp4_tail
.Lp4_red:                          # horizontal reduction
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm0     # full vector sum
    vaddsd %xmm6, %xmm0, %xmm0     # + scalar tail sum
    vmulsd %xmm3, %xmm0, %xmm0     # * alpha
    vaddsd (%r14,%rax,8), %xmm0, %xmm0   # + w[i]
    vmovsd %xmm0, (%r14,%rax,8)
    lea    (%rbp,%rbx,8), %rbp
    inc    %rax
    cmp    %rbx, %rax
    jb     .Lp4_outer

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size gemver, .-gemver
