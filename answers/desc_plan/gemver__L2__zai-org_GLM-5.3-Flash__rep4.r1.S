# gemver -- x86-64 GNU assembler (AT&T), System V ABI.
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Step 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
# Step 2: x[i]     = x[i] + beta*sum_j A[j*n+i]*y[j] + z[i]
# Step 3: w[i]     = w[i] + alpha*sum_j A[i*n+j]*x[j]
#
# AVX (256-bit) with AVX2 register-form broadcast; no AVX-512, no FMA.
# All 32-byte accesses are unaligned (vmovupd class); scalar tails use
# 8-byte accesses, so no buffer is ever read/written past n elements.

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
    mov  64(%rsp), %rbp          # x   (8th integer argument)
    mov  72(%rsp), %r12          # y   (9th integer argument)
    mov  80(%rsp), %r13          # z   (10th integer argument)

    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta

    mov  %rdi, %r15
    shl  $3, %r15                # r15 = 8*n : row stride of A in bytes

    vmovapd %xmm0, %xmm8         # xmm8 = alpha (kept for whole function)
    vbroadcastsd %xmm1, %ymm9    # ymm9 = beta broadcast (lane0 = beta scalar)

    mov  %rdi, %rax
    and  $-4, %rax
    shl  $3, %rax                # rax = V = 8*(n & ~3) : vector-part limit

# ======================= Phase 1: A = A + u1*v1^T + u2*v2^T =======================
# Row-wise: broadcast u1[i], u2[i]; sweep row i of A contiguously.
    mov  %rsi, %r14              # r14 = current row of A
    xor  %r10, %r10              # r10 = row counter i
.Lp1_row:
    vbroadcastsd (%rdx), %ymm0   # u1[i] broadcast (lane0 = scalar)
    vbroadcastsd (%r8), %ymm5    # u2[i] broadcast (lane0 = scalar)
    xor  %r11, %r11              # r11 = byte index of j
    cmp  %rax, %r11              # skip vector loop if V == 0 (n < 4)
    jae  .Lp1_tail
.Lp1_vec:
    vmovupd (%rcx,%r11), %ymm2   # v1[j..j+3]
    vmovupd (%r9,%r11), %ymm3    # v2[j..j+3]
    vmovupd (%r14,%r11), %ymm4   # A[i][j..j+3]
    vmulpd %ymm0, %ymm2, %ymm6   # u1[i]*v1
    vmulpd %ymm5, %ymm3, %ymm3   # u2[i]*v2
    vaddpd %ymm6, %ymm4, %ymm4   # A + u1v1
    vaddpd %ymm3, %ymm4, %ymm4   # (A + u1v1) + u2v2
    vmovupd %ymm4, (%r14,%r11)
    add  $32, %r11
    cmp  %rax, %r11
    jne  .Lp1_vec
.Lp1_tail:                       # scalar tail: 0..3 remaining elements
    cmp  %r15, %r11
    jae  .Lp1_next
.Lp1_tail_l:
    vmovsd (%rcx,%r11), %xmm1    # v1[j]
    vmovsd (%r9,%r11), %xmm2     # v2[j]
    vmulsd %xmm1, %xmm0, %xmm1   # u1[i]*v1[j]
    vmulsd %xmm2, %xmm5, %xmm2   # u2[i]*v2[j]
    vmovsd (%r14,%r11), %xmm3    # A[i][j]
    vaddsd %xmm1, %xmm3, %xmm3   # A + u1v1
    vaddsd %xmm2, %xmm3, %xmm3   # + u2v2
    vmovsd %xmm3, (%r14,%r11)
    add  $8, %r11
    cmp  %r15, %r11
    jb   .Lp1_tail_l
.Lp1_next:
    add  $8, %rdx                # advance u1 pointer
    add  $8, %r8                 # advance u2 pointer
    add  %r15, %r14              # next row of A
    inc  %r10
    cmp  %rdi, %r10
    jb   .Lp1_row

# ======================= Phase 2: x = x + beta*A^T*y + z =======================
# Column-block register accumulation; each A element read exactly once, rows
# swept sequentially.  beta multiplies only the A^T*y sum, never the input x.
    mov  %r15, %r14
    imul %rdi, %r14              # r14 = 8*n*n: total byte volume of A
    mov  %rax, %rcx              # rcx = V : block-loop limit
    xor  %r8, %r8                # r8 = byte offset of current 4-column block
    test %rcx, %rcx              # no full blocks when n < 4: skip to scalar cols
    jz   .Lp2_col
.Lp2_block:
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    vmovupd (%rbp,%r8), %ymm4    # x_old (4 input x values, kept separately)
    mov  %rsi, %r10
    add  %r8, %r10               # r10 = &A[j][i0] for this block
    mov  %r12, %rax              # rax = y pointer
    lea  (%r10,%r14), %r11       # r11 = row-sweep end pointer
.Lp2_row:
    vbroadcastsd (%rax), %ymm1   # y[j] broadcast
    vmovupd (%r10), %ymm2        # A[j][i0..i0+3]
    vmulpd %ymm1, %ymm2, %ymm3   # A*y
    vaddpd %ymm3, %ymm0, %ymm0   # acc += A*y
    add  $8, %rax
    add  %r15, %r10
    cmp  %r11, %r10
    jne  .Lp2_row
.Lp2_epi:
    vmulpd %ymm9, %ymm0, %ymm0   # beta*acc
    vaddpd %ymm4, %ymm0, %ymm0   # + x_old
    vmovupd (%r13,%r8), %ymm5    # z block
    vaddpd %ymm5, %ymm0, %ymm0   # + z
    vmovupd %ymm0, (%rbp,%r8)    # store final x[i0..i0+3]
    add  $32, %r8
    cmp  %rcx, %r8
    jne  .Lp2_block
# Scalar remainder columns i = n&~3 .. n-1 (1..3 columns, strided A access)
.Lp2_col:
    cmp  %r15, %r8
    jae  .Lp2_done
    lea  (%rsi,%r8), %r10        # r10 = &A[0][i]
    mov  %r12, %rax              # y pointer
    vxorpd %xmm0, %xmm0, %xmm0   # scalar acc = 0
    mov  %rdi, %r11              # j countdown
.Lp2_col_j:
    vmovsd (%r10), %xmm2         # A[j][i]
    vmovsd (%rax), %xmm1         # y[j]
    vmulsd %xmm1, %xmm2, %xmm2   # A*y
    vaddsd %xmm2, %xmm0, %xmm0   # acc += A*y
    add  $8, %rax
    add  %r15, %r10
    dec  %r11
    jne  .Lp2_col_j
    vmulsd %xmm9, %xmm0, %xmm0   # beta*acc
    vmovsd (%rbp,%r8), %xmm1     # x_old
    vaddsd %xmm1, %xmm0, %xmm0   # + x_old
    vaddsd (%r13,%r8), %xmm0, %xmm0   # + z[i]
    vmovsd %xmm0, (%rbp,%r8)     # store final x[i]
    add  $8, %r8
    jmp  .Lp2_col
.Lp2_done:

# ======================= Phase 3: w = w + alpha*A*x =======================
# Row-wise axpy: s[j] = alpha*x[j] broadcast; sweep row j of A contiguously
# while accumulating into w (ascending j order, input w read as base).
    mov  %rdi, %rax
    and  $-4, %rax
    shl  $3, %rax                # rax = V (recompute; rax was destroyed)
    mov  %rsi, %r14              # r14 = current row of A
    mov  %rbp, %rdx              # rdx = x pointer (rdx free since Phase 1)
    mov  %rdi, %r10              # r10 = j countdown
.Lp3_j:
    vmovsd (%rdx), %xmm3         # x[j]
    vmulsd %xmm8, %xmm3, %xmm3   # s = alpha*x[j]
    vbroadcastsd %xmm3, %ymm2    # s broadcast
    xor  %r11, %r11              # r11 = byte index of i
    cmp  %rax, %r11              # skip vector loop if V == 0 (n < 4)
    jae  .Lp3_tail
.Lp3_vec:
    vmovupd (%r14,%r11), %ymm5   # A[j][..]
    vmulpd %ymm2, %ymm5, %ymm6   # s*A
    vmovupd (%rbx,%r11), %ymm4   # w[..]
    vaddpd %ymm6, %ymm4, %ymm4   # w + s*A
    vmovupd %ymm4, (%rbx,%r11)
    add  $32, %r11
    cmp  %rax, %r11
    jne  .Lp3_vec
.Lp3_tail:                       # scalar tail: 0..3 remaining elements
    cmp  %r15, %r11
    jae  .Lp3_next
.Lp3_tail_l:
    vmulsd (%r14,%r11), %xmm3, %xmm6   # s*A[j][i]
    vaddsd (%rbx,%r11), %xmm6, %xmm6   # w[i] + s*A
    vmovsd %xmm6, (%rbx,%r11)
    add  $8, %r11
    cmp  %r15, %r11
    jb   .Lp3_tail_l
.Lp3_next:
    add  $8, %rdx                # advance x pointer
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
