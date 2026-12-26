# gemver -- x86-64 GNU assembler (AT&T), System V ABI.
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Step 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
# Step 2: x[i] = x[i] + beta*sum_j A[j*n+i]*y[j] + z[i]
# Step 3: w[i] = w[i] + alpha*sum_j A[i*n+j]*x[j]
#
# AVX/AVX2, no AVX-512, no FMA.  Every inner loop walks A contiguously
# row-major; scalar tails (1..3 elements) cover n % 4 != 0 exactly, so no
# element is ever touched out of bounds.  The accumulation order and
# grouping per element matches the plain scalar C formulation:
#   Step 2 term per j: (beta * A[j][i]) * y[j], added into x[i] in
#     ascending j, then x[i] += z[i].
#   Step 3 term per j: (alpha * A[i][j]) * x[j], added into w[i] in
#     ascending j.

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  56(%rsp), %rbx          # w   (7th integer argument)
    mov  64(%rsp), %rbp          # x   (8th)
    mov  72(%rsp), %r12          # y   (9th)
    mov  80(%rsp), %r13          # z   (10th)

    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta

    mov  %rdi, %r15
    shl  $3, %r15                # r15 = 8*n : row stride of A in bytes

    vbroadcastsd %xmm0, %ymm10   # ymm10 = alpha broadcast (all lanes)
    vbroadcastsd %xmm1, %ymm9    # ymm9  = beta broadcast (lane0 = scalar beta)

    mov  %rdi, %rax
    and  $-4, %rax
    shl  $3, %rax                # rax = V = 8*(n & ~3) : vector-part limit

# ================= Phase 1: A = A + u1*v1^T + u2*v2^T =================
# Per row i: broadcast u1[i], u2[i]; sweep row i of A contiguously.
# Element order: (A + u1[i]*v1[j]) + u2[i]*v2[j].
    mov  %rsi, %r14              # r14 = &A[i][0]
    mov  %rdi, %r10              # r10 = row countdown
.Lp1_row:
    vbroadcastsd (%rdx), %ymm0   # u1[i] (lane0 = scalar)
    vbroadcastsd (%r8), %ymm5    # u2[i] (lane0 = scalar)
    xor  %r11, %r11              # r11 = byte index j*8
    cmp  %rax, %r11              # skip vector loop if V == 0 (n < 4)
    jae  .Lp1_tail
.Lp1_vec:
    vmovupd (%rcx,%r11), %ymm2   # v1[j..j+3]
    vmovupd (%r9,%r11), %ymm3    # v2[j..j+3]
    vmovupd (%r14,%r11), %ymm4   # A[i][j..j+3]
    vmulpd %ymm2, %ymm0, %ymm6   # u1[i]*v1
    vaddpd %ymm6, %ymm4, %ymm4   # A + u1v1
    vmulpd %ymm3, %ymm5, %ymm3   # u2[i]*v2
    vaddpd %ymm3, %ymm4, %ymm4   # + u2v2
    vmovupd %ymm4, (%r14,%r11)
    add  $32, %r11
    cmp  %rax, %r11
    jb   .Lp1_vec
.Lp1_tail:                       # remaining 0..3 elements
    cmp  %r15, %r11
    jae  .Lp1_next
.Lp1_tail_l:
    vmovsd (%rcx,%r11), %xmm2    # v1[j]
    vmovsd (%r9,%r11), %xmm3     # v2[j]
    vmovsd (%r14,%r11), %xmm4    # A[i][j]
    vmulsd %xmm2, %xmm0, %xmm6   # u1[i]*v1[j]
    vaddsd %xmm6, %xmm4, %xmm4   # A + u1v1
    vmulsd %xmm3, %xmm5, %xmm2   # u2[i]*v2[j]
    vaddsd %xmm2, %xmm4, %xmm4   # + u2v2
    vmovsd %xmm4, (%r14,%r11)
    add  $8, %r11
    cmp  %r15, %r11
    jb   .Lp1_tail_l
.Lp1_next:
    add  $8, %rdx                # next u1 element
    add  $8, %r8                 # next u2 element
    add  %r15, %r14              # next row of A
    dec  %r10
    jne  .Lp1_row

# ================= Phase 2: x = x + beta*A^T*y + z =================
# Column blocks of 4: acc starts at the old x[i0..i0+3]; over rows
# j = 0..n-1: acc += (beta*A[j][i0..i0+3]) * y[j]; finally acc += z.
# Each A element is read exactly once; rows are swept sequentially.
    mov  %r15, %r14
    imul %rdi, %r14              # r14 = 8*n*n : total byte volume of A
    mov  %rax, %rcx              # rcx = V : block-loop limit
    xor  %r8, %r8                # r8 = byte offset of current 4-column block
    test %rcx, %rcx              # no full blocks when n < 4
    jz   .Lp2_col
.Lp2_block:
    vmovupd (%rbp,%r8), %ymm0    # acc = x_old[i0..i0+3]
    mov  %rsi, %r10
    add  %r8, %r10               # r10 = &A[0][i0]
    mov  %r12, %rax              # rax = y pointer
    lea  (%r10,%r14), %r11       # r11 = row-sweep end pointer
.Lp2_row:
    vbroadcastsd (%rax), %ymm1   # y[j]
    vmovupd (%r10), %ymm2        # A[j][i0..i0+3]
    vmulpd %ymm2, %ymm9, %ymm3   # beta*A
    vmulpd %ymm1, %ymm3, %ymm3   # (beta*A)*y[j]
    vaddpd %ymm3, %ymm0, %ymm0   # acc += term
    add  $8, %rax
    add  %r15, %r10
    cmp  %r11, %r10
    jb   .Lp2_row
    vmovupd (%r13,%r8), %ymm5    # z block
    vaddpd %ymm5, %ymm0, %ymm0   # + z
    vmovupd %ymm0, (%rbp,%r8)    # store final x[i0..i0+3]
    add  $32, %r8
    cmp  %rcx, %r8
    jb   .Lp2_block
# Scalar remainder columns i = n&~3 .. n-1 (1..3 columns, strided A access)
.Lp2_col:
    cmp  %r15, %r8
    jae  .Lp2_done
    lea  (%rsi,%r8), %r10        # r10 = &A[0][i]
    mov  %r12, %rax              # y pointer
    vmovsd (%rbp,%r8), %xmm0     # acc = x_old[i]
    mov  %rdi, %r11              # j countdown
.Lp2_col_j:
    vmovsd (%r10), %xmm2         # A[j][i]
    vmulsd %xmm2, %xmm9, %xmm3   # beta*A
    vmulsd (%rax), %xmm3, %xmm3  # (beta*A)*y[j]
    vaddsd %xmm3, %xmm0, %xmm0   # acc += term
    add  $8, %rax
    add  %r15, %r10
    dec  %r11
    jne  .Lp2_col_j
    vaddsd (%r13,%r8), %xmm0, %xmm0   # + z[i]
    vmovsd %xmm0, (%rbp,%r8)          # store final x[i]
    add  $8, %r8
    jmp  .Lp2_col
.Lp2_done:

# ================= Phase 3: w = w + alpha*A*x =================
# Per j (ascending): broadcast x[j], then for every i of row j of A:
#   w[i] += (alpha*A[j][i]) * x[j].  For each fixed i the terms are added
# in ascending j order, exactly like the scalar formulation; the input w
# is the accumulator base.
    mov  %rdi, %rax
    and  $-4, %rax
    shl  $3, %rax                # rax = V (recompute)
    mov  %rsi, %r14              # r14 = &A[j][0]
    mov  %rbp, %rdx              # rdx = x pointer
    mov  %rdi, %r10              # r10 = j countdown
.Lp3_j:
    vbroadcastsd (%rdx), %ymm2   # x[j] broadcast (lane0 = scalar)
    xor  %r11, %r11              # r11 = byte index i*8
    cmp  %rax, %r11              # skip vector loop if V == 0 (n < 4)
    jae  .Lp3_tail
.Lp3_vec:
    vmovupd (%r14,%r11), %ymm5   # A[j][i..i+3]
    vmulpd %ymm5, %ymm10, %ymm6  # alpha*A
    vmulpd %ymm2, %ymm6, %ymm6   # (alpha*A)*x[j]
    vmovupd (%rbx,%r11), %ymm4   # w[i..i+3]
    vaddpd %ymm6, %ymm4, %ymm4   # w + term
    vmovupd %ymm4, (%rbx,%r11)
    add  $32, %r11
    cmp  %rax, %r11
    jb   .Lp3_vec
.Lp3_tail:                       # remaining 0..3 elements
    cmp  %r15, %r11
    jae  .Lp3_next
.Lp3_tail_l:
    vmulsd (%r14,%r11), %xmm10, %xmm6   # alpha*A[j][i]
    vmulsd %xmm2, %xmm6, %xmm6          # (alpha*A)*x[j]
    vaddsd (%rbx,%r11), %xmm6, %xmm6    # w[i] + term
    vmovsd %xmm6, (%rbx,%r11)
    add  $8, %r11
    cmp  %r15, %r11
    jb   .Lp3_tail_l
.Lp3_next:
    add  $8, %rdx                # next x element
    add  %r15, %r14              # next row of A
    dec  %r10
    jne  .Lp3_j

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size gemver, .-gemver
