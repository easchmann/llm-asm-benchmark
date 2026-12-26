# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64:
#   n     -> rdi      alpha -> xmm0     beta  -> xmm1
#   A     -> rsi      u1    -> rdx      v1    -> rcx
#   u2    -> r8       v2    -> r9
#   w     -> 8(%rsp)  x     -> 16(%rsp) y     -> 24(%rsp)  z -> 32(%rsp)
#
# Computation:
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[c]    += beta * A[r][c] * y[r]      (uses updated A)
#   3) x[c]    += z[c]
#   4) w[i]    += alpha * sum_j A[i][j]*x[j] (uses updated A and x)

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov 48(%rsp), %r10          # w
    mov 56(%rsp), %r11          # x
    mov 64(%rsp), %rbx          # y
    mov 72(%rsp), %r12          # z

    mov %rdi, %r15
    and $-4, %r15               # r15 = n & ~3 (vector loop bound)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   for all i, j
# The broadcast is over u1[i]/u2[i] (one scalar per row); v1/v2 are
# loaded as normal vectors of four different elements per iteration.
# ------------------------------------------------------------------
    xor %r14d, %r14d            # i = 0
    mov %rsi, %r13              # r13 -> A row 0
.Lrow1:
    vbroadcastsd (%rdx,%r14,8), %ymm2       # u1[i]
    vbroadcastsd (%r8,%r14,8),  %ymm3       # u2[i]
    xor %eax, %eax              # j = 0
.Lvec1:
    cmp %r15, %rax
    jae .Ltail1
    vmovupd (%r13,%rax,8), %ymm4            # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5            # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5             # u1[i]*v1[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rax,8),  %ymm6            # v2[j..j+3]
    vmulpd  %ymm3, %ymm6, %ymm6             # u2[i]*v2[j..j+3]
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lvec1
.Ltail1:
    cmp %rdi, %rax
    jae .Lnext1
    vmulsd (%rcx,%rax,8), %xmm2, %xmm5      # u1[i]*v1[j]
    vmulsd (%r9,%rax,8),  %xmm3, %xmm6      # u2[i]*v2[j]
    vaddsd (%r13,%rax,8), %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    inc %rax
    jmp .Ltail1
.Lnext1:
    lea (%r13,%rdi,8), %r13     # next row of A
    inc %r14
    cmp %rdi, %r14
    jb .Lrow1

# ------------------------------------------------------------------
# Step 2: x[c] += beta * A[r][c] * y[r]   for all r, c
# (x[c] += (A^T y)[c] * beta)  -- uses the fully updated A
# ------------------------------------------------------------------
    xor %r14d, %r14d            # r = 0
    mov %rsi, %r13              # r13 -> A row 0
    vbroadcastsd %xmm1, %ymm7   # beta
.Lrow2:
    vbroadcastsd (%rbx,%r14,8), %ymm2       # y[r]
    vmulpd %ymm7, %ymm2, %ymm2              # t = beta*y[r] (all lanes)
    xor %eax, %eax              # c = 0
.Lvec2:
    cmp %r15, %rax
    jae .Ltail2
    vmulpd  (%r13,%rax,8), %ymm2, %ymm4     # t * A[r][c..c+3]
    vaddpd  (%r11,%rax,8), %ymm4, %ymm4     # x[c..c+3] += ...
    vmovupd %ymm4, (%r11,%rax,8)
    add $4, %rax
    jmp .Lvec2
.Ltail2:
    cmp %rdi, %rax
    jae .Lnext2
    vmulsd (%r13,%rax,8), %xmm2, %xmm4      # t * A[r][c]  (lane 0 = true value)
    vaddsd (%r11,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    inc %rax
    jmp .Ltail2
.Lnext2:
    lea (%r13,%rdi,8), %r13
    inc %r14
    cmp %rdi, %r14
    jb .Lrow2

# ------------------------------------------------------------------
# Step 3: x[c] += z[c]   for all c
# ------------------------------------------------------------------
    xor %eax, %eax
.Lvec3:
    cmp %r15, %rax
    jae .Ltail3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add $4, %rax
    jmp .Lvec3
.Ltail3:
    cmp %rdi, %rax
    jae .Lstep4
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    inc %rax
    jmp .Ltail3

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * sum_j A[i][j]*x[j]   for all i
# (uses updated A and updated x)
# ------------------------------------------------------------------
.Lstep4:
    xor %r14d, %r14d            # i = 0
    mov %rsi, %r13              # r13 -> A row 0
.Lrow4:
    vxorpd %ymm3, %ymm3, %ymm3  # accumulator (4 partial sums)
    xor %eax, %eax              # j = 0
.Lvec4:
    cmp %r15, %rax
    jae .Ltail4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  (%r13,%rax,8), %ymm5, %ymm4     # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    add $4, %rax
    jmp .Lvec4
.Ltail4:
    cmp %rdi, %rax
    jae .Lred4
    vmovsd (%r11,%rax,8), %xmm5
    vmulsd (%r13,%rax,8), %xmm5, %xmm5      # A[i][j] * x[j]
    vaddsd %xmm5, %xmm3, %xmm3
    inc %rax
    jmp .Ltail4
.Lred4:
    # reduce 4 lanes of ymm3 to one double
    vextractf128 $1, %ymm3, %xmm4           # xmm4 = (l2, l3)
    vaddpd %xmm4, %xmm3, %xmm3              # xmm3 = (l0+l2, l1+l3)
    vhaddpd %xmm3, %xmm3, %xmm3             # lane 0 = grand total
    vmulsd %xmm0, %xmm3, %xmm4              # alpha * d
    vaddsd (%r10,%r14,8), %xmm4, %xmm4      # w[i] + alpha*d
    vmovsd %xmm4, (%r10,%r14,8)
    lea (%r13,%rdi,8), %r13
    inc %r14
    cmp %rdi, %r14
    jb .Lrow4

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size gemver, .-gemver
