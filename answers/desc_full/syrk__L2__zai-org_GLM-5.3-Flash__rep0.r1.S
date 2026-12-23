# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha * A * A^T + beta * C on the lower triangle (j <= i)
# of the n x n matrix C.  A is n x m, row-major.  Entries of C above the
# diagonal are left unchanged.
#
# System V AMD64: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
#                 rdx = C, rcx = A.
#
# Strategy: for every row i, for every column j <= i, form the dot
# product of row i of A with row j of A (vectorized with AVX, 4 doubles
# per vector, tail handled scalar), then write
#     C[i][j] = alpha * dot + beta * C[i][j].

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $24, %rsp                  # keep rsp 16-byte aligned

    movsd  %xmm0, (%rsp)              # store alpha
    movsd  %xmm1, 8(%rsp)             # store beta
    vbroadcastsd (%rsp), %ymm5        # ymm5 = alpha broadcast
    vbroadcastsd 8(%rsp), %ymm6       # ymm6 = beta  broadcast

    mov    %rdi, %r12                 # r12 = n
    mov    %rsi, %r13                 # r13 = m
    mov    %rdx, %r14                 # r14 = C
    mov    %rcx, %r15                 # r15 = A

    # r11 = (m / 4) * 4  : element index where the scalar tail begins
    mov    %rsi, %r11
    shr    $2, %r11
    shl    $2, %r11

    xor    %r8d, %r8d                 # r8 = i = 0
    mov    %r14, %rbx                 # rbx -> C row i
    mov    %r15, %rbp                 # rbp -> A row i

.Li_loop:                             # over rows i = 0 .. n-1
    xor    %r9d, %r9d                 # r9 = j = 0  (j runs 0 .. i inclusive)
    mov    %r15, %r10                 # r10 -> A row j

.Lj_loop:
    vxorpd %ymm0, %ymm0, %ymm0       # accumulate dot product, zeroed
    xor    %eax, %eax                 # rax = element index into the row
    test   %r11, %r11
    jz     .Lscalar_tail

.Lk_loop:                             # vector part of the dot product
    vmovupd (%rbp,%rax,8), %ymm1     # A[i][rax .. rax+3]
    vmovupd (%r10,%rax,8), %ymm2     # A[j][rax .. rax+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax                 # advance by one 4-double block
    cmp     %r11, %rax
    jb      .Lk_loop

.Lscalar_tail:                        # scalar tail of the dot product
    # rax = 4 * (m / 4) here (also valid when r11 == 0)
.Lt_loop:
    cmp    %r13, %rax
    jae    .Ldot_done
    vmovsd (%rbp,%rax,8), %xmm1
    vmovsd (%r10,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rax
    jmp    .Lt_loop

.Ldot_done:
    # reduce the 4 lanes of ymm0 to a single sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2     # xmm2 = high lane of xmm0
    vaddsd  %xmm2, %xmm0, %xmm0       # xmm0 = dot product

    # C[i][j] = alpha * dot + beta * C[i][j]
    vmovsd  (%rbx,%r9,8), %xmm2       # C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2       # beta * C[i][j]
    vmulsd  %xmm5, %xmm0, %xmm0       # alpha * dot
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r9,8)       # store back

    inc     %r9
    lea     (%r10,%r13,8), %r10       # A row j pointer += m doubles
    cmp     %r8, %r9
    jbe     .Lj_loop                  # continue while j <= i

    # advance to next row
    lea     (%rbx,%r12,8), %rbx       # C row pointer += n doubles
    lea     (%rbp,%r13,8), %rbp       # A row pointer += m doubles
    inc     %r8
    cmp     %r12, %r8
    jb      .Li_loop

    vzeroupper
    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size syrk, .-syrk
