# gemver - x86-64 implementation (SSE2/AVX/AVX2), System V AMD64 ABI
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Algorithm:
#   1) A   = A + u1 v1^T + u2 v2^T
#   2) x   = x + beta * A^T * y + z        (z added right after)
#   3) w   = w + alpha * A * x
#
# Arguments on entry:
#   rdi = n                 xmm0 = alpha    xmm1 = beta
#   rsi = A                 rdx  = u1       rcx = v1
#   r8  = u2                r9   = v2
#   [rsp +  8] = w   [rsp + 16] = x
#   [rsp + 24] = y   [rsp + 32] = z
#
# After the prologue (4 pushes = 32 bytes, 16 bytes of spill):
#   [rsp     ] = alpha          [rsp +  8] = beta
#   [rsp + 56] = w              [rsp + 64] = x
#   [rsp + 72] = y              [rsp + 80] = z
#
# Persistent registers used inside:  r15 = n, rsi = A
#   rbx = x, rbp = y (then w), r14 = z
# Scratch: rdi, r10, r11, rax, rdx, rcx, r8, r9 (never call anything)

    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    vmovsd %xmm0, (%rsp)             # spill alpha
    vmovsd %xmm1, 8(%rsp)            # spill beta
    movq   %rdi, %r15                # r15 = n

# ------------------------------------------------------------------
# 1) A = A + u1 v1^T + u2 v2^T      (row i of A is contiguous)
# ------------------------------------------------------------------
    movq   %rsi, %r10                # r10 -> A[i][0]
    xorl   %edi, %edi                # i = 0
.Lp1_i:
    vbroadcastsd (%rdx,%rdi,8), %ymm8    # ymm8 = u1[i]
    vbroadcastsd (%r8,%rdi,8), %ymm9     # ymm9 = u2[i]
    xorl   %r11d, %r11d              # j = 0
    movq   %r15, %rax
    shrq   $2, %rax                  # number of 4-wide chunks
    testq  %rax, %rax
    je     .Lp1_tail
    .p2align 4
.Lp1_vec:
    vmovupd (%r10,%r11,8), %ymm0     # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1     # v1[j..j+3]
    vmulpd  %ymm8, %ymm1, %ymm1      # u1[i]*v1[j..]
    vmovupd (%r9,%r11,8), %ymm2      # v2[j..j+3]
    vmulpd  %ymm9, %ymm2, %ymm2      # u2[i]*v2[j..]
    vaddpd  %ymm1, %ymm0, %ymm0      # A + u1*v1
    vaddpd  %ymm2, %ymm0, %ymm0      #       + u2*v2
    vmovupd %ymm0, (%r10,%r11,8)
    addq    $4, %r11
    decq    %rax
    jne    .Lp1_vec
.Lp1_tail:
    cmpq   %r15, %r11
    jge    .Lp1_next
.Lp1_s:
    vmovsd (%r10,%r11,8), %xmm0
    vmovsd (%rcx,%r11,8), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1
    vmovsd (%r9,%r11,8), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r11,8)
    incq   %r11
    cmpq   %r15, %r11
    jl     .Lp1_s
.Lp1_next:
    leaq   (%r10,%r15,8), %r10       # advance to row i+1
    incq   %rdi
    cmpq   %r15, %rdi
    jl     .Lp1_i

# ------------------------------------------------------------------
# 2) x = x + beta * A^T * y + z
#    Loops are interchanged (j outer, i inner) so that row j of A is
#    accessed contiguously; for each fixed i the accumulation over j
#    still happens in increasing j order, exactly as written in C.
# ------------------------------------------------------------------
    movq   64(%rsp), %rbx            # rbx = x
    movq   72(%rsp), %rbp            # rbp = y
    vbroadcastsd 8(%rsp), %ymm5      # ymm5 = beta
    movq   %rsi, %r10                # r10 -> A[j][0]
    xorl   %edi, %edi                # j = 0
.Lp2_j:
    vbroadcastsd (%rbp,%rdi,8), %ymm4    # ymm4 = y[j]
    xorl   %r11d, %r11d              # i = 0
    movq   %r15, %rax
    shrq   $2, %rax
    testq  %rax, %rax
    je     .Lp2_tail
    .p2align 4
.Lp2_vec:
    vmovupd (%r10,%r11,8), %ymm0     # A[j][i..i+3]
    vmulpd  %ymm5, %ymm0, %ymm0      # beta * A[j][i..]
    vmulpd  %ymm4, %ymm0, %ymm0      #        * y[j]
    vmovupd (%rbx,%r11,8), %ymm1     # x[i..i+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r11,8)
    addq    $4, %r11
    decq    %rax
    jne    .Lp2_vec
.Lp2_tail:
    cmpq   %r15, %r11
    jge    .Lp2_next
.Lp2_s:
    vmovsd (%r10,%r11,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd (%rbx,%r11,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%r11,8)
    incq   %r11
    cmpq   %r15, %r11
    jl     .Lp2_s
.Lp2_next:
    leaq   (%r10,%r15,8), %r10       # next row of A
    incq   %rdi
    cmpq   %r15, %rdi
    jl     .Lp2_j

# ---- x = x + z ---------------------------------------------------
    movq   80(%rsp), %r14            # r14 = z
    xorl   %r11d, %r11d
    movq   %r15, %rax
    shrq   $2, %rax
    testq  %rax, %rax
    je     .Lp2z_tail
    .p2align 4
.Lp2z_vec:
    vmovupd (%rbx,%r11,8), %ymm0
    vmovupd (%r14,%r11,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r11,8)
    addq    $4, %r11
    decq    %rax
    jne    .Lp2z_vec
.Lp2z_tail:
    cmpq   %r15, %r11
    jge    .Lp3_begin
.Lp2z_s:
    vmovsd (%rbx,%r11,8), %xmm0
    vmovsd (%r14,%r11,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%r11,8)
    incq   %r11
    cmpq   %r15, %r11
    jl     .Lp2z_s

# ------------------------------------------------------------------
# 3) w = w + alpha * A * x        (row i of A contiguous)
# ------------------------------------------------------------------
.Lp3_begin:
    movq   56(%rsp), %rbp            # rbp = w
    vbroadcastsd (%rsp), %ymm3       # ymm3 = alpha
    movq   %rsi, %r10                # r10 -> A[i][0]
    xorl   %edi, %edi                # i = 0
.Lp3_i:
    vxorpd %ymm0, %ymm0, %ymm0       # 4 partial sums of the row
    vxorpd %xmm4, %xmm4, %xmm4       # tail partial sum
    xorl   %r11d, %r11d              # j = 0
    movq   %r15, %rax
    shrq   $2, %rax
    testq  %rax, %rax
    je     .Lp3_tail
    .p2align 4
.Lp3_vec:
    vmovupd (%r10,%r11,8), %ymm1     # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1      # alpha * A[i][j..]
    vmovupd (%rbx,%r11,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1      #        * x[j..]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    decq    %rax
    jne    .Lp3_vec
.Lp3_tail:
    cmpq   %r15, %r11
    jge    .Lp3_reduce
.Lp3_s:
    vmovsd (%r10,%r11,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmulsd (%rbx,%r11,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    incq   %r11
    cmpq   %r15, %r11
    jl     .Lp3_s
.Lp3_reduce:
    vextractf128 $1, %ymm0, %xmm1        # lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0          # 2 partials
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          # 1 partial
    vaddsd  %xmm4, %xmm0, %xmm0          # + tail
    vaddsd  (%rbp,%rdi,8), %xmm0, %xmm0  # + w[i]
    vmovsd  %xmm0, (%rbp,%rdi,8)
    leaq    (%r10,%r15,8), %r10          # next row of A
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Lp3_i

    vzeroupper
    addq   $16, %rsp
    popq   %r15
    popq   %r14
    popq   %rbp
    popq   %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
