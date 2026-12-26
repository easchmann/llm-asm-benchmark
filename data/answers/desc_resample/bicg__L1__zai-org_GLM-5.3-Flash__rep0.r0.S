# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 arguments:
#   rdi = m
#   rsi = n
#   rdx = A            (n x m, row major)
#   rcx = s            (m elements, output)
#   r8  = q            (n elements, output)
#   r9  = p            (m elements)
#   stack[0] (8(%rsp) at entry) = r (n elements)
#
# Computes:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       q[i] = sum_j A[i*m + j] * p[j]
#       s[j] += r[i] * A[i*m + j]    for all j
#
# Uses only AVX / AVX2 (SSE2 scalar paths avoided; everything VEX encoded).
# No calls, no AVX-512.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdi, %rbx              # rbx = m
    mov  40(%rsp), %r10          # r10 = r    (entry rsp+8, four pushes => rsp+40)

    # ---- zero s[0..m-1] ----
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = +0.0 x4
    mov  %rcx, %r11              # r11 = s cursor
    mov  %rbx, %rax              # rax = remaining count
.Lzvec:
    cmp  $4, %rax
    jb   .Lzrem
    vmovupd %ymm0, (%r11)
    add  $32, %r11
    sub  $4, %rax
    jmp  .Lzvec
.Lzrem:
    test %rax, %rax
    je   .Lzdone
    vmovsd %xmm0, (%r11)
    add  $8, %r11
    dec  %rax
    jmp  .Lzrem
.Lzdone:

    # ---- main loop over rows ----
.Lrow:
    test %rsi, %rsi
    je   .Ldone

    vbroadcastsd (%r10), %ymm5   # ymm5 = r[i] broadcast to all lanes

    vxorpd %ymm1, %ymm1, %ymm1   # ymm1 = dot-product accumulator (4-wide)
    vxorpd %ymm7, %ymm7, %ymm7   # xmm7 = scalar dot accumulator for remainder
    mov  %rdx, %rax              # rax = cursor into current A row
    mov  %r9,  %r13              # r13 = cursor into p
    mov  %rcx, %r12              # r12 = cursor into s
    mov  %rbx, %r14              # r14 = j counter

.Lv:                             # ---- 4-wide vector body ----
    cmp  $4, %r14
    jb   .Lsv
    vmovupd (%rax), %ymm2        # row block
    vmovupd (%r13), %ymm3        # p block
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1   # dot accumulation
    vmulpd %ymm5, %ymm2, %ymm4   # r[i] * row block
    vaddpd (%r12), %ymm4, %ymm4  # += s block
    vmovupd %ymm4, (%r12)        # store back to s
    add  $32, %rax
    add  $32, %r13
    add  $32, %r12
    sub  $4, %r14
    jmp  .Lv

.Lsv:                            # ---- scalar remainder (j < 4 left) ----
    test %r14, %r14
    je   .Lq
    vmovsd (%rax), %xmm2
    vmovsd (%r13), %xmm3
    vmulsd %xmm3, %xmm2, %xmm4
    vaddsd %xmm4, %xmm7, %xmm7   # dot accumulation
    vmulsd %xmm5, %xmm2, %xmm6   # r[i] * A[i][j]
    vaddsd (%r12), %xmm6, %xmm6  # += s[j]
    vmovsd %xmm6, (%r12)         # store back to s
    add  $8, %rax
    add  $8, %r13
    add  $8, %r12
    dec  %r14
    jmp  .Lsv

.Lq:                             # ---- store q[i] = horizontal sum ----
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1   # lane pair sums of the vector partials
    vaddsd %xmm7, %xmm1, %xmm1   # add scalar remainder into low lane
    vhaddpd %xmm1, %xmm1, %xmm1  # low lane = total sum
    vmovsd %xmm1, (%r8)          # q[i]
    add  $8, %r8

    # advance row pointer by m doubles, r pointer by 1, next row
    mov  %rbx, %rax
    shl  $3, %rax
    add  %rax, %rdx
    add  $8, %r10
    dec  %rsi
    jmp  .Lrow

.Ldone:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
