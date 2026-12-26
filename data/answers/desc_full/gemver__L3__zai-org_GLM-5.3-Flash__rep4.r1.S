# gemver -- x86-64 GNU assembler (AT&T syntax), System V ABI, Linux
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Step 2: x[i]    += beta * A[j][i] * y[j]   (for all j), then x[i] += z[i]
# Step 3: w[i]    += alpha * A[i][j] * x[j]  (uses updated x)
#
# Register usage:
#   %rbx = n, %r12 = A, %r13 = w, %r14 = x, %r15 = y
#   stack: (%rsp) = alpha, 8(%rsp) = beta
#   argument regs kept during phase 1: %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
#
# NOTE: all vector loops check the trip count BEFORE the first iteration,
# so they are safe even when the vector body limit (n & ~3) is zero (n < 4).

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $24, %rsp                  # keeps %rsp 16-byte aligned

    mov    %rdi, %rbx                 # n
    mov    %rsi, %r12                 # A
    mov    16(%rbp), %r13             # w
    mov    24(%rbp), %r14             # x
    mov    32(%rbp), %r15             # y
    movsd  %xmm0, (%rsp)              # save alpha
    movsd  %xmm1, 8(%rsp)             # save beta
    # %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2 (used in phase 1)

    # ---------------- Phase 1: A += outer(u1,v1) + outer(u2,v2) ----------------
    xor    %r10d, %r10d               # i = 0
.Lp1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm5 # u1[i] in all lanes
    vbroadcastsd (%r8,%r10,8),  %ymm6 # u2[i] in all lanes
    mov    %r10, %r11
    imul   %rbx, %r11                 # i*n
    lea    (%r12,%r11,8), %rax        # &A[i][0]
    mov    %rbx, %rdi
    and    $-4, %rdi                  # n & ~3 (vector body limit)
    xor    %esi, %esi                 # j = 0
.Lp1_vec:
    cmp    %rdi, %rsi                 # check BEFORE first iteration
    jae    .Lp1_sc
    vmovupd (%rcx,%rsi,8), %ymm0      # v1[j..j+3]
    vmulpd  %ymm5, %ymm0, %ymm0       # u1[i]*v1[j]
    vmovupd (%r9,%rsi,8),  %ymm1      # v2[j..j+3]
    vmulpd  %ymm6, %ymm1, %ymm1       # u2[i]*v2[j]
    vmovupd (%rax,%rsi,8), %ymm2      # A[i][j..]
    vaddpd  %ymm0, %ymm2, %ymm2       # A + u1[i]*v1[j]
    vaddpd  %ymm1, %ymm2, %ymm2       # ... + u2[i]*v2[j]
    vmovupd %ymm2, (%rax,%rsi,8)
    add    $4, %rsi
    jmp    .Lp1_vec
.Lp1_sc:
    cmp    %rbx, %rsi
    jae    .Lp1_next
    vmovsd (%rcx,%rsi,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0        # u1[i]*v1[j]
    vmovsd (%r9,%rsi,8),  %xmm1
    vmulsd %xmm6, %xmm1, %xmm1        # u2[i]*v2[j]
    vmovsd (%rax,%rsi,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%rsi,8)
    inc    %rsi
    jmp    .Lp1_sc
.Lp1_next:
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp1_row

    # ---------------- Phase 2: x += beta * A^T * y ----------------
    vbroadcastsd 8(%rsp), %ymm5       # beta in all lanes
    xor    %r10d, %r10d               # j = 0
.Lp2_j:
    vbroadcastsd (%r15,%r10,8), %ymm6 # y[j] in all lanes
    mov    %r10, %r11
    imul   %rbx, %r11                 # j*n
    lea    (%r12,%r11,8), %rax        # &A[j][0]
    mov    %rbx, %rdi
    and    $-4, %rdi
    xor    %esi, %esi                 # i = 0
.Lp2_vec:
    cmp    %rdi, %rsi                 # check BEFORE first iteration
    jae    .Lp2_sc
    vmovupd (%rax,%rsi,8), %ymm0      # A[j][i..i+3]
    vmulpd  %ymm5, %ymm0, %ymm0       # beta * A[j][i]
    vmulpd  %ymm6, %ymm0, %ymm0       # ... * y[j]
    vmovupd (%r14,%rsi,8), %ymm1      # x[i..i+3]
    vaddpd  %ymm0, %ymm1, %ymm1       # x + beta*A*y
    vmovupd %ymm1, (%r14,%rsi,8)
    add    $4, %rsi
    jmp    .Lp2_vec
.Lp2_sc:
    cmp    %rbx, %rsi
    jae    .Lp2_next
    vmovsd (%rax,%rsi,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0        # beta * A[j][i]
    vmulsd %xmm6, %xmm0, %xmm0        # ... * y[j]
    vaddsd (%r14,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rsi,8)
    inc    %rsi
    jmp    .Lp2_sc
.Lp2_next:
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp2_j

    # x[i] += z[i]
    mov    40(%rbp), %rax             # z
    mov    %rbx, %rdi
    and    $-4, %rdi
    xor    %esi, %esi
.Lp2z_vec:
    cmp    %rdi, %rsi                 # check BEFORE first iteration
    jae    .Lp2z_sc
    vmovupd (%r14,%rsi,8), %ymm0
    vaddpd  (%rax,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rsi,8)
    add    $4, %rsi
    jmp    .Lp2z_vec
.Lp2z_sc:
    cmp    %rbx, %rsi
    jae    .Lp3
    vmovsd (%r14,%rsi,8), %xmm0
    vaddsd (%rax,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rsi,8)
    inc    %rsi
    jmp    .Lp2z_sc

    # ---------------- Phase 3: w += alpha * A * x ----------------
.Lp3:
    movsd  (%rsp), %xmm3              # alpha
    xor    %r10d, %r10d               # i = 0
.Lp3_i:
    vmovsd (%r13,%r10,8), %xmm4       # w[i]
    mov    %r10, %r11
    imul   %rbx, %r11                 # i*n
    lea    (%r12,%r11,8), %rax        # &A[i][0]
    xor    %esi, %esi                 # j = 0
.Lp3_j:
    vmovsd (%rax,%rsi,8), %xmm0       # A[i][j]
    vmulsd %xmm3, %xmm0, %xmm0        # alpha * A[i][j]
    vmulsd (%r14,%rsi,8), %xmm0, %xmm0 # ... * x[j]
    vaddsd %xmm0, %xmm4, %xmm4        # w[i] += term (j ascending)
    inc    %rsi
    cmp    %rbx, %rsi
    jb     .Lp3_j
    vmovsd %xmm4, (%r13,%r10,8)
    inc    %r10
    cmp    %rbx, %r10
    jb     .Lp3_i

    vzeroupper
    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gemver, .-gemver
