# gemver -- Polybench-style kernel, x86-64 System V, GNU/AT&T syntax.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Uses AVX (256-bit) plus AVX2 broadcast (vbroadcastsd).
#
# Step 4 note: a scalar tail accumulator must live in a register that is
# NOT the xmm alias of the vector accumulator (ymm7), because writing an
# xmm register with a VEX-encoded instruction zeroes bits 255:128 of the
# corresponding ymm register.

    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function

# Register assignment (System V):
#   args:   n=rdi  alpha=xmm0  beta=xmm1  A=rsi  u1=rdx  v1=rcx  u2=r8  v2=r9
#   stack:  w=8(rsp) x=16(rsp) y=24(rsp) z=32(rsp) on entry
#   working:
#     xmm0 = alpha,  xmm1 = beta          (kept the whole way through)
#     r15 = n,  rsi = n & ~3  (vector-loop column limit)
#     r13 = current row base of A (advances 8*n per row)
#     r14 = row index i
#     r10 = w, r11 = x, rbx = y, r12 = z
#     rax = column index, rdx/rcx/r8/r9 = u1/v1/u2/v2
#     ymm2..ymm7 = temporaries, xmm5 = scalar tail accumulator (step 4)
gemver:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15                         # 40 bytes -> stack args at 48..72

    mov    48(%rsp), %r10               # w
    mov    56(%rsp), %r11               # x
    mov    64(%rsp), %rbx               # y
    mov    72(%rsp), %r12               # z

    mov    %rsi, %r13                   # A base
    mov    %rdi, %r15                   # n
    mov    %rdi, %rsi
    andq   $-4, %rsi                    # n & ~3 : vector part bound

# ------------------------------------------------------------------
# Step 1:  A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    xor    %r14d, %r14d                 # i = 0
.L1row:
    vbroadcastsd (%rdx,%r14,8), %ymm3    # u1[i] in all lanes
    vbroadcastsd (%r8,%r14,8),  %ymm4    # u2[i] in all lanes
    xor    %eax, %eax                   # j = 0
.L1vec:
    cmp    %rsi, %rax                   # j < n & ~3 ?
    jae    .L1tail
    vmulpd (%rcx,%rax,8), %ymm3, %ymm2   # u1[i]*v1[j..j+3]
    vmulpd (%r9,%rax,8),  %ymm4, %ymm5   # u2[i]*v2[j..j+3]
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd (%r13,%rax,8), %ymm2, %ymm2   # + A[i][j..j+3]
    vmovupd %ymm2, (%r13,%rax,8)
    add    $4, %rax
    jmp    .L1vec
.L1tail:
    cmp    %r15, %rax                   # j < n ?
    jae    .L1rowdone
    vmulsd (%rcx,%rax,8), %xmm3, %xmm5   # u1[i]*v1[j]
    vmulsd (%r9,%rax,8),  %xmm4, %xmm6   # u2[i]*v2[j]
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd (%r13,%rax,8), %xmm5, %xmm5   # + A[i][j]
    vmovsd %xmm5, (%r13,%rax,8)
    inc    %rax
    jmp    .L1tail
.L1rowdone:
    mov    %r15, %rax
    shl    $3, %rax
    add    %rax, %r13                   # next row of A (+8n)
    inc    %r14
    cmp    %r15, %r14
    jb     .L1row

# ------------------------------------------------------------------
# Step 2:  x[i] <- x[i] + beta * sum_j A[j][i] * y[j]
#          done column-wise, one row of A at a time:
#          x[c] += (beta*y[r]) * A[r][c]
# ------------------------------------------------------------------
    mov    %r15, %rax
    imul   %r15, %rax                   # n*n
    shl    $3, %rax
    sub    %rax, %r13                   # r13 back to A base

    xor    %r14d, %r14d                 # r = 0
.L2row:
    vmulsd (%rbx,%r14,8), %xmm1, %xmm2  # beta * y[r]
    vbroadcastsd %xmm2, %ymm2           # AVX2 register broadcast
    xor    %eax, %eax                   # c = 0
.L2vec:
    cmp    %rsi, %rax
    jae    .L2tail
    vmulpd (%r13,%rax,8), %ymm2, %ymm4  # s * A[r][c..c+3]
    vaddpd (%r11,%rax,8), %ymm4, %ymm4  # + x[c..c+3]
    vmovupd %ymm4, (%r11,%rax,8)
    add    $4, %rax
    jmp    .L2vec
.L2tail:
    cmp    %r15, %rax
    jae    .L2rowdone
    vmulsd (%r13,%rax,8), %xmm2, %xmm3  # s * A[r][c]
    vaddsd (%r11,%rax,8), %xmm3, %xmm3  # + x[c]
    vmovsd %xmm3, (%r11,%rax,8)
    inc    %rax
    jmp    .L2tail
.L2rowdone:
    mov    %r15, %rax
    shl    $3, %rax
    add    %rax, %r13
    inc    %r14
    cmp    %r15, %r14
    jb     .L2row

# ------------------------------------------------------------------
# Step 3:  x[i] <- x[i] + z[i]
# ------------------------------------------------------------------
    xor    %eax, %eax
.L3vec:
    cmp    %rsi, %rax
    jae    .L3tail
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd (%r12,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add    $4, %rax
    jmp    .L3vec
.L3tail:
    cmp    %r15, %rax
    jae    .L3done
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd (%r12,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    inc    %rax
    jmp    .L3tail
.L3done:

# ------------------------------------------------------------------
# Step 4:  w[i] <- w[i] + alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
    mov    %r15, %rax
    imul   %r15, %rax                   # n*n
    shl    $3, %rax
    sub    %rax, %r13                   # r13 back to A base

    xor    %r14d, %r14d                 # i = 0
.L4row:
    xor    %eax, %eax                   # j = 0
    vxorpd %ymm7, %ymm7, %ymm7          # 4-lane vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5          # scalar tail accumulator (own reg!)
.L4vec:
    cmp    %rsi, %rax
    jae    .L4tail
    vmovupd (%r13,%rax,8), %ymm3        # A[i][j..j+3]
    vmulpd (%r11,%rax,8), %ymm3, %ymm3  # * x[j..j+3]
    vaddpd %ymm3, %ymm7, %ymm7
    add    $4, %rax
    jmp    .L4vec
.L4tail:
    cmp    %r15, %rax
    jae    .L4reduce
    vmovsd (%r11,%rax,8), %xmm3         # x[j]
    vmulsd (%r13,%rax,8), %xmm3, %xmm3  # * A[i][j]
    vaddsd %xmm3, %xmm5, %xmm5          # accumulate in xmm5 (NOT xmm7)
    inc    %rax
    jmp    .L4tail
.L4reduce:
    vextractf128 $1, %ymm7, %xmm4       # upper pair
    vaddpd  %xmm7, %xmm4, %xmm4         # pair the two halves
    vhaddpd %xmm4, %xmm4, %xmm4         # dot product of the full row
    vaddsd  %xmm5, %xmm4, %xmm4         # add scalar tail part
    vmulsd  %xmm0, %xmm4, %xmm4         # alpha * d
    vaddsd (%r10,%r14,8), %xmm4, %xmm4  # + w[i]
    vmovsd  %xmm4, (%r10,%r14,8)
    mov    %r15, %rax
    shl    $3, %rax
    add    %rax, %r13                   # next row of A (+8n)
    inc    %r14
    cmp    %r15, %r14
    jb     .L4row

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gemver, .-gemver
