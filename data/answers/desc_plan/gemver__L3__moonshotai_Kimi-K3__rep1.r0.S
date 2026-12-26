# gemver - x86-64, GNU assembler, AT&T syntax, System V AMD64 ABI
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
#   rdi = n          xmm0 = alpha   xmm1 = beta
#   rsi = A          rdx  = u1      rcx  = v1
#   r8  = u2         r9   = v2
#   stack (at entry): w=[rsp+8], x=[rsp+16], y=[rsp+24], z=[rsp+32]
#
# Phases:
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i] += beta * sum_j A[j][i]*y[j]   (row-wise saxpy into x),
#      then x[i] += z[i]
#   3) w[i] += alpha * sum_j A[i][j]*x[j]  (row-wise dot products)
#
# Register use after prologue:
#   rdi = n            rsi = A base        rbp = n & ~3 (vec bound)
#   r10 = w            r11 = x             rbx = y        r12 = z
#   r13 = outer index  r14 = row pointer   r15 = row stride (8n)  rax = j
#   xmm0 = alpha, xmm1 = beta (preserved throughout)

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10              # w
    movq    64(%rsp), %r11              # x
    movq    72(%rsp), %rbx              # y
    movq    80(%rsp), %r12              # z

    movq    %rdi, %r15
    shlq    $3, %r15                    # row stride = 8*n bytes
    movq    %rdi, %rbp
    andq    $-4, %rbp                   # rbp = n with low 2 bits clear

# ---------------- Phase 1: A += u1*v1^T + u2*v2^T ----------------
    movq    %rsi, %r14                  # row pointer = A row 0
    xorq    %r13, %r13                  # i = 0
.Lp1_outer:
    cmpq    %rdi, %r13
    jge     .Lp1_done
    vbroadcastsd (%rdx,%r13,8), %ymm2   # u1[i] broadcast (AVX)
    vbroadcastsd (%r8,%r13,8), %ymm3    # u2[i] broadcast
    xorq    %rax, %rax                  # j = 0
.Lp1_vec:
    cmpq    %rbp, %rax
    jge     .Lp1_tail
    vmovupd (%rcx,%rax,8), %ymm4        # v1[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm5         # v2[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4         # u1*v1 + u2*v2
    vmovupd (%r14,%rax,8), %ymm6        # A[i][j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_vec
.Lp1_tail:
    cmpq    %rdi, %rax
    jge     .Lp1_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp1_tail
.Lp1_next:
    addq    %r15, %r14                  # next row of A
    incq    %r13
    jmp     .Lp1_outer
.Lp1_done:

# ---------------- Phase 2a: x += beta * (A^T y), row-wise ----------------
    movq    %rsi, %r14                  # row pointer = A row 0
    xorq    %r13, %r13                  # j = 0
.Lp2_outer:
    cmpq    %rdi, %r13
    jge     .Lp2a_done
    vmovsd  (%rbx,%r13,8), %xmm2        # y[j]
    vmulsd  %xmm1, %xmm2, %xmm2         # t = beta*y[j]
    vbroadcastsd %xmm2, %ymm2           # broadcast t (AVX2)
    xorq    %rax, %rax                  # i = 0
.Lp2_vec:
    cmpq    %rbp, %rax
    jge     .Lp2_tail
    vmovupd (%r14,%rax,8), %ymm4        # A[j][i..i+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # t * A[j][i..i+3]
    vmovupd (%r11,%rax,8), %ymm5        # x[i..i+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %rdi, %rax
    jge     .Lp2_next
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp2_tail
.Lp2_next:
    addq    %r15, %r14
    incq    %r13
    jmp     .Lp2_outer
.Lp2a_done:

# ---------------- Phase 2b: x += z ----------------
    xorq    %rax, %rax
.Lp2z_vec:
    cmpq    %rbp, %rax
    jge     .Lp2z_tail
    vmovupd (%r12,%rax,8), %ymm4        # z[i..i+3]
    vmovupd (%r11,%rax,8), %ymm5        # x[i..i+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp2z_vec
.Lp2z_tail:
    cmpq    %rdi, %rax
    jge     .Lp2z_done
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp2z_tail
.Lp2z_done:

# ---------------- Phase 3: w += alpha * (A x) ----------------
    movq    %rsi, %r14                  # row pointer = A row 0
    xorq    %r13, %r13                  # i = 0
.Lp3_outer:
    cmpq    %rdi, %r13
    jge     .Lp3_done
    vxorpd  %ymm8, %ymm8, %ymm8         # accumulator = 0
    xorq    %rax, %rax                  # j = 0
.Lp3_vec:
    cmpq    %rbp, %rax
    jge     .Lp3_reduce
    vmovupd (%r14,%rax,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm5        # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8
    addq    $4, %rax
    jmp     .Lp3_vec
.Lp3_reduce:
    vextractf128 $1, %ymm8, %xmm4       # horizontal sum of ymm8 -> xmm8 low
    vaddpd  %xmm4, %xmm8, %xmm8
    vshufpd $1, %xmm8, %xmm8, %xmm4
    vaddpd  %xmm4, %xmm8, %xmm8         # low lane = sum of 4 partial sums
.Lp3_tail:
    cmpq    %rdi, %rax
    jge     .Lp3_store
    vmovsd  (%r14,%rax,8), %xmm4        # A[i][j]
    vmovsd  (%r11,%rax,8), %xmm5        # x[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    incq    %rax
    jmp     .Lp3_tail
.Lp3_store:
    vmulsd  %xmm0, %xmm8, %xmm8         # alpha * dot
    vmovsd  (%r10,%r13,8), %xmm4        # w[i]
    vaddsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r13,8)
    addq    %r15, %r14
    incq    %r13
    jmp     .Lp3_outer
.Lp3_done:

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
