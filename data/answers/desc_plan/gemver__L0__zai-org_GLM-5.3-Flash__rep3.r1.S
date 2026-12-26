# gemver — x86-64, GNU assembler, AT&T syntax, System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Uses AVX (256-bit) with VEX-encoded scalar double tails.
# Remaining elements handled with short scalar loops (at most 3 per block).

    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments shifted by 6 pushes (48 bytes):
    #   56(%rsp) = w, 64(%rsp) = x, 72(%rsp) = y, 80(%rsp) = z
    mov 56(%rsp), %r12          # r12 = w
    mov 64(%rsp), %r13          # r13 = x
    mov 72(%rsp), %r14          # r14 = y
    mov 80(%rsp), %r15          # r15 = z

    mov %rdi, %rbx              # rbx = n
    mov %rsi, %rbp              # rbp = A base
    mov %rdi, %r10
    shl $3, %r10                # r10 = 8*n (row stride in bytes)

    # rdx = u1, rcx = v1, r8 = u2, r9 = v2 (unchanged from entry)
    # ymm0 = alpha broadcast (low lane kept scalar), ymm1 = beta later

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha in all lanes (xmm0 low = alpha)

# ------------------------------------------------------------------
# PHASE 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    mov %rbp, %rsi              # rsi = current A row base
    mov %rbx, %rax              # rax = row counter (i)
.Lrow1:
    vbroadcastsd (%rdx), %ymm2  # ymm2 = u1[i] broadcast
    vbroadcastsd (%r8),  %ymm3  # ymm3 = u2[i] broadcast
    add $8, %rdx
    add $8, %r8

    xor %r11d, %r11d            # r11 = j = 0
    mov %rbx, %rdi
    and $-4, %rdi               # rdi = n & ~3 (full vector blocks)
    jmp .Lchk1
.Lv1:
    vmovupd (%rcx,%r11,8), %ymm4        # v1[j..j+3]
    vmovupd (%r9,%r11,8),  %ymm5        # v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # u1[i]*v1[j..]
    vmulpd  %ymm3, %ymm5, %ymm5         # u2[i]*v2[j..]
    vaddpd  %ymm5, %ymm4, %ymm4         # sum of the two products
    vmovupd (%rsi,%r11,8), %ymm6        # A[i][j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%r11,8)        # store back
    add $4, %r11
.Lchk1:
    cmp %r11, %rdi
    ja .Lv1
    # scalar tail: j = (n&~3) .. n-1  (at most 3 iterations)
    # exit when r11 >= n  <=>  rbx <= r11  => jbe
.Lt1:
    cmp %r11, %rbx
    jbe .Lrow1end
    movsd  (%rcx,%r11,8), %xmm4         # v1[j]
    movsd  (%r9,%r11,8),  %xmm5         # v2[j]
    mulsd  %xmm2, %xmm4                 # u1[i]*v1[j]   (xmm2 low = u1[i])
    mulsd  %xmm3, %xmm5                 # u2[i]*v2[j]   (xmm3 low = u2[i])
    addsd  %xmm5, %xmm4
    movsd  (%rsi,%r11,8), %xmm6         # A[i][j]
    addsd  %xmm4, %xmm6
    movsd  %xmm6, (%rsi,%r11,8)
    inc %r11
    jmp .Lt1
.Lrow1end:
    add %r10, %rsi
    dec %rax
    jnz .Lrow1

# ------------------------------------------------------------------
# PHASE 2:  x[i] += beta * A[j][i] * y[j]
# Loops interchanged (j outer, i inner) for contiguous access; for each
# x[i] the contributions still arrive in ascending j, so summation
# order per element is preserved.
# ------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta in all lanes (xmm1 low = beta)
    mov %rbp, %rsi              # rsi = A row j base
    xor %r11d, %r11d            # r11 = j
.Lrow2:
    vbroadcastsd (%r14,%r11,8), %ymm2   # ymm2 = y[j] broadcast
    xor %eax, %eax              # rax = i = 0
    mov %rbx, %rdi
    and $-4, %rdi               # rdi = n & ~3
    jmp .Lchk2
.Lv2:
    vmovupd (%rsi,%rax,8), %ymm3        # A[j][i..i+3]
    vmulpd  %ymm1, %ymm3, %ymm3         # beta*A
    vmulpd  %ymm2, %ymm3, %ymm3         # *y[j]
    vmovupd (%r13,%rax,8), %ymm4        # x[i..i+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add $4, %rax
.Lchk2:
    cmp %rax, %rdi
    ja .Lv2
.Lt2:
    cmp %rax, %rbx
    jbe .Lrow2end
    movsd  (%rsi,%rax,8), %xmm3         # A[j][i]
    mulsd  %xmm1, %xmm3                 # beta*A   (xmm1 low = beta)
    mulsd  %xmm2, %xmm3                 # *y[j]    (xmm2 low = y[j])
    movsd  (%r13,%rax,8), %xmm4         # x[i]
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lt2
.Lrow2end:
    add %r10, %rsi
    inc %r11
    cmp %r11, %rbx
    ja .Lrow2

# ------------------------------------------------------------------
# PHASE 3:  x[i] += z[i]
# ------------------------------------------------------------------
    xor %eax, %eax              # i = 0
    mov %rbx, %rdi
    and $-4, %rdi               # n & ~3
    jmp .Lchk3
.Lv3:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r15,%rax,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    add $4, %rax
.Lchk3:
    cmp %rax, %rdi
    ja .Lv3
.Lt3:
    cmp %rax, %rbx
    jbe .Ldone3
    movsd  (%r15,%rax,8), %xmm3         # z[i]
    movsd  (%r13,%rax,8), %xmm4         # x[i]
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lt3
.Ldone3:

# ------------------------------------------------------------------
# PHASE 4:  w[i] += alpha * A[i][j] * x[j]
# Inner j loop vectorized; per-term rounding order (alpha*A)*x matches
# the reference.  The horizontal reduction of the 4-lane accumulator
# reorders additions (the only unavoidable FP reassociation here).
# ------------------------------------------------------------------
    mov %rbp, %rsi              # rsi = A row base
    xor %eax, %eax              # rax = i
.Lrow4:
    movsd (%r12,%rax,8), %xmm7          # xmm7 = w[i]
    vpxor %ymm5, %ymm5, %ymm5           # accumulator = 0
    xor %r11d, %r11d            # j = 0
    mov %rbx, %rdi
    and $-4, %rdi               # n & ~3
    jmp .Lchk4
.Lv4:
    vmovupd (%r13,%r11,8), %ymm4        # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm3        # A[i][j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm3         # alpha*A   (ymm0 = alpha)
    vmulpd  %ymm4, %ymm3, %ymm3         # *x[j]
    vaddpd  %ymm3, %ymm5, %ymm5         # acc += term (not fused)
    add $4, %r11
.Lchk4:
    cmp %r11, %rdi
    ja .Lv4
    # horizontal reduction of ymm5: ((s0+s2)+(s1+s3))
    vextractf128 $1, %ymm5, %xmm6
    vaddpd   %xmm6, %xmm5, %xmm5        # {s0+s2, s1+s3}
    vunpckhpd %xmm5, %xmm5, %xmm6       # xmm6 = s1+s3
    vaddsd   %xmm6, %xmm5, %xmm5        # xmm5 low = vector partial sum
    # scalar tail: j = (n&~3) .. n-1
.Lt4:
    cmp %r11, %rbx
    jbe .Lrow4end
    movsd  (%r13,%r11,8), %xmm4         # x[j]
    movsd  (%rsi,%r11,8), %xmm3         # A[i][j]
    mulsd  %xmm0, %xmm3                 # alpha*A
    mulsd  %xmm4, %xmm3                 # *x[j]
    addsd  %xmm3, %xmm5
    inc %r11
    jmp .Lt4
.Lrow4end:
    addsd  %xmm5, %xmm7                 # w[i] += total
    movsd  %xmm7, (%r12,%rax,8)
    add %r10, %rsi
    inc %rax
    cmp %rax, %rbx
    ja .Lrow4

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemver, .-gemver
