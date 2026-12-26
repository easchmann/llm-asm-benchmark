    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Args: m   -> rdi
#       n   -> rsi
#       A   -> rdx
#       s   -> rcx
#       q   -> r8
#       p   -> r9
#       r   -> 48(%rsp) after the 5 pushes (7th argument on stack)
#
# Computes:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#     q[i] = 0
#     for j in 0..m-1:
#       s[j] += r[i] * A[i*m + j]
#       q[i] += A[i*m + j] * p[j]
#
# Register usage:
#   rdi : m (columns)
#   rsi : n (rows, unchanged)
#   rcx : s base
#   r8  : rolling q write pointer
#   r9  : p base
#   rbx : row index i
#   r12 : base of current A row (A + i*m)
#   r13 : column index j
#   r14 : r array base
#   rax,r10,r11,r15 : temporaries
#   ymm4 : broadcast r[i]
#   ymm5 : vector accumulator for q[i]
#   xmm3 : scalar accumulator for q[i] tail
#   ymm0 : A row chunk, ymm1 : s chunk, ymm2 : temp,
#   ymm6 : p chunk, ymm7 : temp
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r14          # r array pointer (stack argument)

    # ---- zero s[0..m-1] -------------------------------------------------
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = zeros
    movq    %rdi, %r11              # remaining count
    movq    %rcx, %rax              # write pointer
.Lzero_vec:
    cmpq    $4, %r11
    jb      .Lzero_tail
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lzero_vec
.Lzero_tail:
    testq   %r11, %r11
    jz      .Lzero_done
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    subq    $1, %r11
    jmp     .Lzero_tail
.Lzero_done:

    # ---- main loops ------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0
    movq    %rdx, %r12              # r12 = A (+ i*m as loop advances)
.Louter:
    # rvec = broadcast r[i]
    vbroadcastsd    (%r14,%rbx,8), %ymm4
    # q[i] accumulators = 0
    vpxor   %xmm5, %xmm5, %xmm5     # vector accumulator
    vpxor   %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    xorl    %r13d, %r13d            # j = 0

.Linner:
    movq    %rdi, %r10              # remaining = m - j
    subq    %r13, %r10
    cmpq    $4, %r10
    jb      .Ltail

    leaq    (%r12,%r13,8), %rax     # &A[i*m + j]
    leaq    (%rcx,%r13,8), %r15     # &s[j]
    leaq    (%r9,%r13,8), %r11      # &p[j]

    vmovupd (%rax), %ymm0           # A[i*m + j .. +3]
    vmulpd  %ymm4, %ymm0, %ymm2     # A * r[i]
    vmovupd (%r15), %ymm1           # s[j .. +3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)           # s[j .. +3] += A*r

    vmovupd (%r11), %ymm6           # p[j .. +3]
    vmulpd  %ymm6, %ymm0, %ymm7     # A * p
    vaddpd  %ymm7, %ymm5, %ymm5     # q accumulator += A*p

    addq    $4, %r13
    jmp     .Linner

.Ltail:
    testq   %r10, %r10
    jz      .Lstore_q
.Ltail_loop:
    leaq    (%r12,%r13,8), %rax     # &A[i*m + j]
    leaq    (%rcx,%r13,8), %r15     # &s[j]
    leaq    (%r9,%r13,8), %r11      # &p[j]

    vmovsd  (%rax), %xmm0           # A[i*m + j]
    vmulsd  %xmm4, %xmm0, %xmm2     # A * r[i]  (low lane of ymm4 == r[i])
    vmovsd  (%r15), %xmm1           # s[j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)           # s[j] += A*r

    vmulsd  (%r11), %xmm0, %xmm2    # A * p[j]
    vaddsd  %xmm2, %xmm3, %xmm3     # q[tail] accumulator += A*p

    addq    $1, %r13
    subq    $1, %r10
    jnz     .Ltail_loop

.Lstore_q:
    # q[i] = horizontal_sum(ymm5) + scalar tail sum (xmm3)
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5     # low lane pairs summed
    vunpckhpd %xmm5, %xmm5, %xmm1   # high result into low lane
    vaddsd  %xmm1, %xmm5, %xmm5     # full 4-way sum
    vaddsd  %xmm3, %xmm5, %xmm5     # plus scalar tail
    vmovsd  %xmm5, (%r8)            # store q[i]

    addq    $8, %r8                 # next q element
    leaq    (%r12,%rdi,8), %r12     # advance A row by m doubles
    addq    $1, %rbx                # ++i
    cmpq    %rsi, %rbx
    jb      .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
