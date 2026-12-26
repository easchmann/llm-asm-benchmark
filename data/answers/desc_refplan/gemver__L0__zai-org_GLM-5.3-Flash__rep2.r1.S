# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, u1=%rdx, v1=%rcx,
#                 u2=%r8, v2=%r9, w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)
#
    .text
    .globl gemver
    .p2align 4
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments (after 5 pushes: retaddr at 40(%rsp))
    mov 48(%rsp), %r10      # w
    mov 56(%rsp), %r11      # x
    mov 64(%rsp), %rbx      # y
    mov 72(%rsp), %r12      # z

    mov %rdi, %r15
    and $-4, %r15           # r15 = n & -4 : end of vector part (columns)

# -----------------------------------------------------------------
# Step 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# -----------------------------------------------------------------
    xor %r14, %r14          # i = 0
    mov %rsi, %r13          # r13 = &A[i*n] (current row)
.Ls1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm3   # u1[i]
    vbroadcastsd (%r8,%r14,8),  %ymm4   # u2[i]
    xor %eax, %eax          # j = 0
.Ls1_vec:
    cmp %r15, %rax
    jae .Ls1_tail
    vmovupd (%rcx,%rax,8), %ymm5        # v1[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5         # u1[i]*v1[j..]
    vmovupd (%r9,%rax,8),  %ymm6        # v2[j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6         # u2[i]*v2[j..]
    vaddpd  %ymm6, %ymm5, %ymm5         # u1[i]*v1 + u2[i]*v2
    vmovupd (%r13,%rax,8), %ymm7        # A[i][j..]
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)
    add $4, %rax
    jmp .Ls1_vec
.Ls1_tail:
    cmp %rdi, %rax
    jae .Ls1_next
    vmovsd (%r13,%rax,8), %xmm5         # A[i][j]
    vmulsd (%rcx,%rax,8), %xmm3, %xmm6  # u1[i]*v1[j]
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd (%r9,%rax,8),  %xmm4, %xmm6  # u2[i]*v2[j]
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    inc %rax
    jmp .Ls1_tail
.Ls1_next:
    lea (%r13,%rdi,8), %r13             # next row (row stride = 8*n bytes)
    inc %r14
    cmp %rdi, %r14
    jb .Ls1_row

# -----------------------------------------------------------------
# Step 2: x[i] += beta * A[j][i] * y[j]
#   processed row by row: t = beta*y[r],
#   then for every column c: x[c] += t * A[r][c]
# -----------------------------------------------------------------
    xor %r14, %r14          # r = 0
    mov %rsi, %r13
.Ls2_row:
    vmulsd (%rbx,%r14,8), %xmm1, %xmm3  # t = beta * y[r]
    vbroadcastsd %xmm3, %ymm3
    xor %eax, %eax          # c = 0
.Ls2_vec:
    cmp %r15, %rax
    jae .Ls2_tail
    vmovupd (%r13,%rax,8), %ymm5        # A[r][c..]
    vmulpd  %ymm3, %ymm5, %ymm5         # t * A[r][c..]
    vaddpd  (%r11,%rax,8), %ymm5, %ymm5 # x[c..] += ...
    vmovupd %ymm5, (%r11,%rax,8)
    add $4, %rax
    jmp .Ls2_vec
.Ls2_tail:
    cmp %rdi, %rax
    jae .Ls2_next
    vmulsd (%r13,%rax,8), %xmm3, %xmm5
    vaddsd (%r11,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r11,%rax,8)
    inc %rax
    jmp .Ls2_tail
.Ls2_next:
    lea (%r13,%rdi,8), %r13
    inc %r14
    cmp %rdi, %r14
    jb .Ls2_row

# -----------------------------------------------------------------
# Step 3: x[i] += z[i]
# -----------------------------------------------------------------
    xor %eax, %eax
.Ls3_vec:
    cmp %r15, %rax
    jae .Ls3_tail
    vmovupd (%r12,%rax,8), %ymm5        # z[c..]
    vaddpd  (%r11,%rax,8), %ymm5, %ymm5 # x[c..] + z[c..]
    vmovupd %ymm5, (%r11,%rax,8)
    add $4, %rax
    jmp .Ls3_vec
.Ls3_tail:
    cmp %rdi, %rax
    jae .Ls4_begin
    vmovsd (%r11,%rax,8), %xmm5         # x[c]
    vaddsd (%r12,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r11,%rax,8)
    inc %rax
    jmp .Ls3_tail

# -----------------------------------------------------------------
# Step 4: w[i] += alpha * (sum_j A[i][j]*x[j])
#   NOTE: the scalar tail uses its own accumulator (%xmm10) because
#   a scalar vaddsd into an xmm register would zero the upper bits of
#   the 256-bit accumulator, losing lanes 1..3.
# -----------------------------------------------------------------
.Ls4_begin:
    xor %r14, %r14          # i = 0
    mov %rsi, %r13
.Ls4_row:
    vxorpd %ymm5, %ymm5, %ymm5          # vector accumulator (4 lanes)
    vxorpd %ymm10, %ymm10, %ymm10       # scalar tail accumulator
    xor %eax, %eax          # j = 0
.Ls4_vec:
    cmp %r15, %rax
    jae .Ls4_tail
    vmovupd (%r13,%rax,8), %ymm6        # A[i][j..]
    vmulpd  (%r11,%rax,8), %ymm6, %ymm6 # * x[j..]
    vaddpd  %ymm6, %ymm5, %ymm5
    add $4, %rax
    jmp .Ls4_vec
.Ls4_tail:
    cmp %rdi, %rax
    jae .Ls4_red
    vmovsd (%r13,%rax,8), %xmm6         # A[i][j]
    vmulsd (%r11,%rax,8), %xmm6, %xmm6  # * x[j]
    vaddsd %xmm6, %xmm10, %xmm10        # accumulate into scalar accumulator
    inc %rax
    jmp .Ls4_tail
.Ls4_red:
    # horizontal sum of the 4 vector lanes
    vextractf128 $1, %ymm5, %xmm7       # high two lanes
    vaddpd  %xmm7, %xmm5, %xmm6         # pair sums
    vhaddpd %xmm6, %xmm6, %xmm6         # low lane = total vector dot product
    vaddsd  %xmm10, %xmm6, %xmm6        # + scalar tail part
    vmulsd %xmm6, %xmm0, %xmm6          # alpha * dot
    vaddsd (%r10,%r14,8), %xmm6, %xmm6  # + w[i]
    vmovsd %xmm6, (%r10,%r14,8)
    lea (%r13,%rdi,8), %r13
    inc %r14
    cmp %rdi, %r14
    jb .Ls4_row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
