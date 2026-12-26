# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha * A*A^T + beta * C on the lower triangle of C
# (including the diagonal); entries above the diagonal are untouched.
#
# System V AMD64: n = rdi, m = rsi, C = rdx, A = rcx, alpha = xmm0, beta = xmm1
# GNU assembler, AT&T syntax. Uses AVX (256-bit), no AVX-512, no calls.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    pushq   %rbx

    # r9 = C row pointer (starts at C, advances by 8*n per row)
    movq    %rdx, %r9
    # r8 = pointer to current row i of A (starts at A)
    movq    %rcx, %r8
    # rdx is reused as the row index i
    xorl    %edx, %edx
    # rbx = m & ~3  (number of k iterations done 4 at a time)
    movq    %rsi, %rbx
    andq    $-4, %rbx

.L_iloop:
    # r10 = pointer to row j of A; reset to A (rcx) for every row i
    movq    %rcx, %r10
    xorl    %r11d, %r11d            # j = 0

.L_jloop:
    # ---- dot product d = sum_k A[i][k] * A[j][k] ----
    # vector part: k in [0, rbx) step 4
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jae     .L_reduce

.L_kloop:
    vmovupd (%r8,%rax,8), %ymm3        # ymm3 = A[i][k .. k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 # ymm3 = A[i]*A[j]
    vaddpd  %ymm3, %ymm2, %ymm2        # accumulate in 4 lanes
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .L_kloop

.L_reduce:
    # horizontal reduction of ymm2 = {a0, a1, a2, a3}
    vextractf128 $1, %ymm2, %xmm3      # xmm3 = {a2, a3}
    vaddpd  %xmm3, %xmm2, %xmm2        # xmm2 low lanes = {a0+a2, a1+a3}
    vhaddpd %xmm2, %xmm2, %xmm2        # xmm2 low lane = a0+a1+a2+a3

    # scalar tail: k in [rbx, m)
    movq    %rbx, %rax
.L_tail:
    cmpq    %rsi, %rax
    jae     .L_tail_done
    vmovsd  (%r8,%rax,8), %xmm4        # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4 # * A[j][k]
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    jmp     .L_tail
.L_tail_done:

    # ---- C[i][j] = alpha * d + beta * C[i][j] ----
    vmulsd  %xmm2, %xmm0, %xmm4          # alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3   # beta * C[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    incq    %r11                         # j++
    leaq    (%r10,%rsi,8), %r10          # A row j pointer += 8*m
    cmpq    %rdx, %r11                   # j <= i ?
    jle     .L_jloop

    incq    %rdx                         # i++
    leaq    (%r9,%rdi,8), %r9            # C row pointer += 8*n
    leaq    (%r8,%rsi,8), %r8            # A row i pointer += 8*m
    cmpq    %rdi, %rdx
    jl      .L_iloop

    popq    %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
