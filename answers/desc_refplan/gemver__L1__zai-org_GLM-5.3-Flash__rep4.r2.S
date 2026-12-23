# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Stack args on entry (after return address at 0(%rsp)):
#   8(%rsp)  = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
#
# Register plan:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# After saving callee-saved regs (6 pushes, 48 bytes -> args at 56,64,72,80):
#   rbp = n, r13 = A row pointer, r14 = row index, r15 = n & -4 (vector limit),
#   r10 = w, r11 = x, rbx = y, r12 = z
#   xmm0/xmm1 keep alpha/beta throughout; ymm2-ymm7 are temporaries.
#
# NOTE: 128-bit VEX stores to an XMM register zero the upper half of the
# corresponding YMM register, so the step-4 scalar tail accumulates in a
# separate XMM register (xmm7) instead of clobbering the vector accumulator.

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

    mov  %rdi, %rbp             # n
    mov  %rsi, %r13             # A
    mov  56(%rsp), %r10         # w
    mov  64(%rsp), %r11         # x
    mov  72(%rsp), %rbx         # y
    mov  80(%rsp), %r12         # z
    mov  %rdi, %r15
    and  $-4, %r15              # r15 = n & -4 (vector part limit)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    xor  %r14, %r14
.L1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r14,8),  %ymm3   # u2[i]
    xor  %rax, %rax
.L1_vec:
    cmp  %r15, %rax
    jae  .L1_tail
    vmovupd (%r13,%rax,8), %ymm4        # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5        # v1[j..]
    vmulpd %ymm2, %ymm5, %ymm5          # u1[i]*v1[j]
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm6         # v2[j..]
    vmulpd %ymm3, %ymm6, %ymm6          # u2[i]*v2[j]
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add  $4, %rax
    jmp  .L1_vec
.L1_tail:
    cmp  %rbp, %rax
    jae  .L1_next
    vmovsd (%rcx,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vmovsd (%r9,%rax,8), %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vmovsd (%r13,%rax,8), %xmm4
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    add  $1, %rax
    jmp  .L1_tail
.L1_next:
    lea  (%r13,%rbp,8), %r13            # next row of A
    add  $1, %r14
    cmp  %rbp, %r14
    jb   .L1_row

# ------------------------------------------------------------------
# Step 2: x[c] += beta * sum_r A[r][c] * y[r]
#         (row by row: x[c] += beta*y[r]*A[r][c])
# ------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3           # beta
    mov  %rsi, %r13
    xor  %r14, %r14
.L2_row:
    vbroadcastsd (%rbx,%r14,8), %ymm2   # y[r]
    vmulpd %ymm3, %ymm2, %ymm2          # beta*y[r]
    xor  %rax, %rax
.L2_vec:
    cmp  %r15, %rax
    jae  .L2_tail
    vmovupd (%r13,%rax,8), %ymm5        # A[r][c..]
    vmulpd %ymm2, %ymm5, %ymm5          # t*A[r][c]
    vaddpd (%r11,%rax,8), %ymm5, %ymm5  # + x[c]
    vmovupd %ymm5, (%r11,%rax,8)
    add  $4, %rax
    jmp  .L2_vec
.L2_tail:
    cmp  %rbp, %rax
    jae  .L2_next
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd (%r11,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r11,%rax,8)
    add  $1, %rax
    jmp  .L2_tail
.L2_next:
    lea  (%r13,%rbp,8), %r13
    add  $1, %r14
    cmp  %rbp, %r14
    jb   .L2_row

# ------------------------------------------------------------------
# Step 3: x[i] += z[i]
# ------------------------------------------------------------------
    xor  %rax, %rax
.L3_vec:
    cmp  %r15, %rax
    jae  .L3_tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add  $4, %rax
    jmp  .L3_vec
.L3_tail:
    cmp  %rbp, %rax
    jae  .L4_prep
    vmovsd (%r12,%rax,8), %xmm4
    vaddsd (%r11,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    add  $1, %rax
    jmp  .L3_tail

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
.L4_prep:
    vbroadcastsd %xmm0, %ymm3           # alpha
    mov  %rsi, %r13
    xor  %r14, %r14
.L4_row:
    vxorpd %ymm4, %ymm4, %ymm4          # dot accumulator (vector part)
    vxorpd %xmm7, %xmm7, %xmm7          # scalar tail accumulator
    xor  %rax, %rax
.L4_vec:
    cmp  %r15, %rax
    jae  .L4_tail
    vmovupd (%r13,%rax,8), %ymm5        # A[i][j..]
    vmovupd (%r11,%rax,8), %ymm6        # x[j..]
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    add  $4, %rax
    jmp  .L4_vec
.L4_tail:
    cmp  %rbp, %rax
    jae  .L4_fin
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd (%r11,%rax,8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7          # does NOT touch ymm4
    add  $1, %rax
    jmp  .L4_tail
.L4_fin:
    # Reduce 4 lanes of ymm4: [a0, a1, a2, a3]
    vhaddpd    %ymm4, %ymm4, %ymm5      # [a0+a1, a0+a1, a2+a3, a2+a3]
    vextractf128 $1, %ymm5, %xmm6       # xmm6 = [a2+a3, a2+a3]
    vaddsd     %xmm6, %xmm5, %xmm5      # a0+a1+a2+a3
    vaddsd     %xmm7, %xmm5, %xmm5      # + scalar tail
    vmulsd %xmm3, %xmm5, %xmm5          # alpha * dot
    vaddsd (%r10,%r14,8), %xmm5, %xmm5  # + w[i]
    vmovsd %xmm5, (%r10,%r14,8)
.L4_next:
    lea  (%r13,%rbp,8), %r13
    add  $1, %r14
    cmp  %rbp, %r14
    jb   .L4_row

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver
