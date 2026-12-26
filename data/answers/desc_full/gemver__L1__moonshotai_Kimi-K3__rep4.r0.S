    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 argument mapping:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
#   stack (at entry): 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
#
# Register plan after prologue:
#   r13 = n, rbp = n & ~3 (vector trip count),
#   rsi = A (base), rdx = u1, rcx = v1, r8 = u2, r9 = v2,
#   r10 = w, r11 = x, rbx = y, r12 = z,
#   r14 = row index, r15 = current row pointer into A, rax = column index
#   ymm15 = alpha broadcast, xmm1 = beta (scalar)

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %rbx          # y
    movq    80(%rsp), %r12          # z

    movq    %rdi, %r13              # n
    movq    %rdi, %rbp
    andq    $-4, %rbp               # n rounded down to a multiple of 4

    vbroadcastsd %xmm0, %ymm15      # alpha in all lanes
    # xmm1 holds beta (scalar) throughout phases 1+2

    # ------------------------------------------------------------------
    # Phases 1+2 fused:
    #   A[j][i] += u1[j]*v1[i] + u2[j]*v2[i]        (rank-2 update)
    #   x[i]    += beta * y[j] * A[j][i]            (column sums)
    # Row j is fully updated before its contribution is added to x,
    # so x accumulates  beta * sum_j A_updated[j][i] * y[j]  as required.
    # ------------------------------------------------------------------
    xorq    %r14, %r14              # j = 0
    movq    %rsi, %r15              # row pointer = A
.Lp12_row:
    cmpq    %r13, %r14
    jge     .Lp12_done

    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[j]
    vbroadcastsd (%r8,%r14,8),  %ymm3   # u2[j]
    vmovsd  (%rbx,%r14,8), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7         # beta * y[j]
    vbroadcastsd %xmm7, %ymm7

    xorq    %rax, %rax              # i = 0
.Lp12_vec:
    cmpq    %rbp, %rax
    jae     .Lp12_rem
    vmovupd (%rcx,%rax,8), %ymm4        # v1[i..i+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # u1[j]*v1[i]
    vmovupd (%r9,%rax,8), %ymm5         # v2[i..i+3]
    vmulpd  %ymm3, %ymm5, %ymm5         # u2[j]*v2[i]
    vmovupd (%r15,%rax,8), %ymm6        # A[j][i..i+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6         # updated A chunk
    vmovupd %ymm6, (%r15,%rax,8)
    vmulpd  %ymm7, %ymm6, %ymm8         # beta*y[j]*A[j][i]
    vaddpd  (%r11,%rax,8), %ymm8, %ymm8 # x[i] += ...
    vmovupd %ymm8, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp12_vec
.Lp12_rem:
    cmpq    %r13, %rax
    jae     .Lp12_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%r15,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r15,%rax,8)
    vmulsd  %xmm7, %xmm6, %xmm8
    vaddsd  (%r11,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp12_rem
.Lp12_next:
    incq    %r14
    leaq    (%r15,%r13,8), %r15         # advance to next row of A
    jmp     .Lp12_row
.Lp12_done:

    # ------------------------------------------------------------------
    # Phase 3: x[i] += z[i]
    # ------------------------------------------------------------------
    xorq    %rax, %rax
.Lp3_vec:
    cmpq    %rbp, %rax
    jae     .Lp3_rem
    vmovupd (%r11,%rax,8), %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp3_vec
.Lp3_rem:
    cmpq    %r13, %rax
    jae     .Lp4_init
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp3_rem

    # ------------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ------------------------------------------------------------------
.Lp4_init:
    xorq    %r14, %r14              # i = 0
    movq    %rsi, %r15              # row pointer = A
.Lp4_row:
    cmpq    %r13, %r14
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane accumulator
    xorq    %rax, %rax              # j = 0
.Lp4_vec:
    cmpq    %rbp, %rax
    jae     .Lp4_horiz
    vmovupd (%r15,%rax,8), %ymm1        # A[i][j..j+3]
    vmulpd  (%r11,%rax,8), %ymm1, %ymm1 # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lp4_vec
.Lp4_horiz:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # scalar partial sum
.Lp4_rem:
    cmpq    %r13, %rax
    jae     .Lp4_store
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  (%r11,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lp4_rem
.Lp4_store:
    vmulsd  %xmm15, %xmm0, %xmm0        # alpha * dot
    vaddsd  (%r10,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r14,8)        # w[i] += ...
    incq    %r14
    leaq    (%r15,%r13,8), %r15         # advance to next row of A
    jmp     .Lp4_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
