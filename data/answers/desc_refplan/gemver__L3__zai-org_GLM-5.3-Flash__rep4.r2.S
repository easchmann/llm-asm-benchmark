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
#
# Register plan:
#   r10 = w, r11 = x, rbx = y, r12 = z (stack args, callee-safe)
#   r13 = n & ~3 (vector loop bound), r14 = current A row pointer,
#   r15 = row index, rax = column index
#   xmm0 keeps alpha, xmm1 keeps beta, xmm8 = scalar-tail accumulator

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # After 6 pushes the stack args sit at 56 / 64 / 72 / 80 bytes above rsp.
    mov 56(%rsp), %r10          # w
    mov 64(%rsp), %r11          # x
    mov 72(%rsp), %rbx          # y
    mov 80(%rsp), %r12          # z

    mov %rdi, %r13
    and $-4, %r13               # r13 = n & ~3  (vector loop bound)
    mov %rsi, %r14              # r14 -> A row 0
    xor %r15d, %r15d            # r15 = row index

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   for all i, j
# ------------------------------------------------------------------
.L1row:
    vbroadcastsd (%rdx,%r15,8), %ymm2       # u1[i]
    vbroadcastsd (%r8,%r15,8),  %ymm3       # u2[i]
    xor %eax, %eax                          # j = 0
.L1vec:
    cmp %r13, %rax
    jae .L1tail
    vmovupd (%r14,%rax,8), %ymm4            # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5            # v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5             # u1[i]*v1[j..]
    vaddpd  %ymm5, %ymm4, %ymm4             # A + u1v1
    vmovupd (%r9,%rax,8),  %ymm5            # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5             # u2[i]*v2[j..]
    vaddpd  %ymm5, %ymm4, %ymm4             # A + u1v1 + u2v2
    vmovupd %ymm4, (%r14,%rax,8)
    add $4, %rax
    jmp .L1vec
.L1tail:
    cmp %rdi, %rax
    jae .L1next
    vmovsd (%rcx,%rax,8), %xmm5             # v1[j]
    vmulsd %xmm2, %xmm5, %xmm5              # u1[i]*v1[j]
    vmovsd (%r14,%rax,8), %xmm4             # A[i][j]
    vaddsd %xmm5, %xmm4, %xmm4              # A + u1v1
    vmovsd (%r9,%rax,8),  %xmm5             # v2[j]
    vmulsd %xmm3, %xmm5, %xmm5              # u2[i]*v2[j]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc %rax
    jmp .L1tail
.L1next:
    lea (%r14,%rdi,8), %r14                 # next row of A
    inc %r15
    cmp %rdi, %r15
    jb .L1row

# ------------------------------------------------------------------
# Step 2: x[c] += beta * A[r][c] * y[r]   for all r, c
# (x[c] += (A^T y)[c] * beta, using the fully updated A)
# ------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm7               # beta (all lanes)
    xor %r15d, %r15d                        # r = 0
    mov %rsi, %r14                          # r14 -> A row 0
.L2row:
    vbroadcastsd (%rbx,%r15,8), %ymm2       # y[r]
    vmulpd %ymm7, %ymm2, %ymm2              # t = beta * y[r] (all lanes;
                                            #  lane 0 also used in scalar tail)
    xor %eax, %eax                          # c = 0
.L2vec:
    cmp %r13, %rax
    jae .L2tail
    vmovupd (%r14,%rax,8), %ymm4            # A[r][c..c+3]
    vmulpd  %ymm2, %ymm4, %ymm4             # t * A[r][c..]
    vaddpd  (%r11,%rax,8), %ymm4, %ymm4     # x[c..c+3] += ...
    vmovupd %ymm4, (%r11,%rax,8)
    add $4, %rax
    jmp .L2vec
.L2tail:
    cmp %rdi, %rax
    jae .L2next
    vmovsd (%r14,%rax,8), %xmm4             # A[r][c]
    vmulsd %xmm2, %xmm4, %xmm4              # t * A[r][c]  (lane 0 holds t)
    vaddsd (%r11,%rax,8), %xmm4, %xmm4      # x[c] += ...
    vmovsd %xmm4, (%r11,%rax,8)
    inc %rax
    jmp .L2tail
.L2next:
    lea (%r14,%rdi,8), %r14
    inc %r15
    cmp %rdi, %r15
    jb .L2row

# ------------------------------------------------------------------
# Step 3: x[c] += z[c]   for all c
# ------------------------------------------------------------------
    xor %eax, %eax
.L3vec:
    cmp %r13, %rax
    jae .L3tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add $4, %rax
    jmp .L3vec
.L3tail:
    cmp %rdi, %rax
    jae .L4
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    inc %rax
    jmp .L3tail

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * sum_j A[i][j]*x[j]   for all i
# (uses the updated A and the updated x)
# Vector part accumulates into 4 lanes of ymm3; the scalar tail has
# its own accumulator in xmm8 so it cannot interfere with the vector
# lanes.  Both are reduced together at the end.
# ------------------------------------------------------------------
.L4:
    xor %r15d, %r15d                        # i = 0
    mov %rsi, %r14                          # r14 -> A row 0
.L4row:
    vxorpd %ymm3, %ymm3, %ymm3              # vector accumulator (4 lanes)
    vxorpd %xmm8, %xmm8, %xmm8              # scalar-tail accumulator
    xor %eax, %eax                          # j = 0
.L4vec:
    cmp %r13, %rax
    jae .L4tail
    vmovupd (%r11,%rax,8), %ymm5            # x[j..j+3]
    vmulpd  (%r14,%rax,8), %ymm5, %ymm4     # A[i][j..] * x[j..]
    vaddpd  %ymm4, %ymm3, %ymm3
    add $4, %rax
    jmp .L4vec
.L4tail:
    cmp %rdi, %rax
    jae .L4red
    vmovsd (%r11,%rax,8), %xmm5             # x[j]
    vmulsd (%r14,%rax,8), %xmm5, %xmm5      # A[i][j] * x[j]
    vaddsd %xmm5, %xmm8, %xmm8
    inc %rax
    jmp .L4tail
.L4red:
    # reduce the 4 lanes of ymm3 plus the scalar tail into one double
    vextractf128 $1, %ymm3, %xmm4           # xmm4 = (l2, l3)
    vaddpd %xmm4, %xmm3, %xmm3              # xmm3 = (l0+l2, l1+l3)
    vunpckhpd %xmm3, %xmm3, %xmm5           # xmm5 lane 0 = l1+l3
    vaddsd %xmm5, %xmm3, %xmm3              # lane 0 = grand total
    vaddsd %xmm8, %xmm3, %xmm3              # add scalar-tail partial sum
    vmulsd %xmm0, %xmm3, %xmm4              # alpha * d
    vaddsd (%r10,%r15,8), %xmm4, %xmm4      # w[i] + alpha*d
    vmovsd %xmm4, (%r10,%r15,8)
    lea (%r14,%rdi,8), %r14                 # next row of A
    inc %r15
    cmp %rdi, %r15
    jb .L4row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemver, .-gemver
