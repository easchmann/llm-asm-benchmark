# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Args (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # save n
    movq    %rdi, %r15          # n

    test    %r15, %r15
    jle     .Ldone

    # fetch stack args: w, x, y, z
    # after the 6 pushes, return address is at 48(%rsp)
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %rbp      # y
    movq    80(%rsp), %r14      # z

    # Keep pointers in stable regs:
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, rbp = y, r14 = z
    # r15 = n
    # alpha in xmm0, beta in xmm1 -- save to xmm8/xmm9 broadcast later

    vmovsd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm1, %xmm1, %xmm1
    vmovddup %xmm0, %xmm8       # alpha broadcast low128
    vmovddup %xmm1, %xmm9       # beta broadcast low128
    vinsertf128 $1, %xmm8, %ymm8, %ymm8   # alpha in ymm8 (4 copies)
    vinsertf128 $1, %xmm9, %ymm9, %ymm9   # beta in ymm9 (4 copies)

    # ----------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ----------------------------------------------------------
    xorq    %rbx, %rbx          # i = 0
.Lstep1_i:
    cmpq    %r15, %rbx
    jge     .Lstep2_init

    vmovsd  (%rdx,%rbx,8), %xmm2     # u1[i]
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = u1[i] bcast

    vmovsd  (%r8,%rbx,8), %xmm3      # u2[i]
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = u2[i] bcast

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r12      # r12 = &A[i*n]

    xorq    %r13, %r13               # j = 0
.Lstep1_j_vec:
    movq    %r15, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jl      .Lstep1_j_scalar

    vmovupd (%r12,%r13,8), %ymm4         # A[i][j..j+3]
    vmovupd (%rcx,%r13,8), %ymm5         # v1[j..j+3]
    vmovupd (%r9,%r13,8), %ymm6          # v2[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5          # u1[i]*v1[j]
    vmulpd  %ymm3, %ymm6, %ymm6          # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%r13,8)

    addq    $4, %r13
    jmp     .Lstep1_j_vec

.Lstep1_j_scalar:
    cmpq    %r15, %r13
    jge     .Lstep1_i_next

    vmovsd  (%r12,%r13,8), %xmm4
    vmovsd  (%rcx,%r13,8), %xmm5
    vmovsd  (%r9,%r13,8), %xmm6
    vmulsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%r13,8)

    incq    %r13
    jmp     .Lstep1_j_scalar

.Lstep1_i_next:
    incq    %rbx
    jmp     .Lstep1_i

    # ----------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    #         (column access -> loop j outer, i inner, accumulate into x)
    # Then Step 3: x[i] += z[i]
    # We'll compute tmp[i] = sum_j A[j][i]*y[j] by iterating j and
    # accumulating scaled rows into x directly using a temp buffer
    # on stack to avoid overlap issues, but x itself is fine since
    # we only read x at start (for += accumulation at end).
    # Approach: for each i: sum = 0; for each j: sum += A[j][i]*y[j];
    #           x[i] += beta*sum;  (naive, correct, O(n^2))
    # ----------------------------------------------------------
.Lstep2_init:
    xorq    %rbx, %rbx          # i = 0
.Lstep2_i:
    cmpq    %r15, %rbx
    jge     .Lstep3_init

    vxorpd  %ymm10, %ymm10, %ymm10   # sum vector accumulator (unused for scalar loop)
    vxorpd  %xmm11, %xmm11, %xmm11   # scalar sum = 0

    xorq    %r13, %r13               # j = 0
.Lstep2_j:
    cmpq    %r15, %r13
    jge     .Lstep2_j_done

    # A[j][i] = A + (j*n + i)*8
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    vmovsd  (%rsi,%rax,8), %xmm4     # A[j][i]
    vmovsd  (%rbp,%r13,8), %xmm5     # y[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm11, %xmm11

    incq    %r13
    jmp     .Lstep2_j

.Lstep2_j_done:
    vmulsd  %xmm9, %xmm11, %xmm11    # * beta
    vmovsd  (%r11,%rbx,8), %xmm4     # x[i]
    vaddsd  %xmm11, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Lstep2_i

    # ----------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ----------------------------------------------------------
.Lstep3_init:
    xorq    %rbx, %rbx
.Lstep3_vec:
    movq    %r15, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lstep3_scalar

    vmovupd (%r11,%rbx,8), %ymm4
    vmovupd (%r14,%rbx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)

    addq    $4, %rbx
    jmp     .Lstep3_vec

.Lstep3_scalar:
    cmpq    %r15, %rbx
    jge     .Lstep4_init

    vmovsd  (%r11,%rbx,8), %xmm4
    vmovsd  (%r14,%rbx,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Lstep3_scalar

    # ----------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ----------------------------------------------------------
.Lstep4_init:
    xorq    %rbx, %rbx          # i = 0
.Lstep4_i:
    cmpq    %r15, %rbx
    jge     .Ldone

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r12      # &A[i*n]

    vxorpd  %ymm10, %ymm10, %ymm10   # vector sum accumulator
    vxorpd  %xmm11, %xmm11, %xmm11   # scalar sum

    xorq    %r13, %r13
.Lstep4_j_vec:
    movq    %r15, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jl      .Lstep4_j_scalar

    vmovupd (%r12,%r13,8), %ymm4
    vmovupd (%r11,%r13,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm10, %ymm10

    addq    $4, %r13
    jmp     .Lstep4_j_vec

.Lstep4_j_scalar:
    cmpq    %r15, %r13
    jge     .Lstep4_reduce

    vmovsd  (%r12,%r13,8), %xmm4
    vmovsd  (%r11,%r13,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm11, %xmm11

    incq    %r13
    jmp     .Lstep4_j_scalar

.Lstep4_reduce:
    # horizontal sum of ymm10 into xmm11-accumulated scalar
    vextractf128 $1, %ymm10, %xmm12
    vaddpd  %xmm12, %xmm10, %xmm10        # xmm10 = [a0+a2, a1+a3]
    vhaddpd %xmm10, %xmm10, %xmm10        # xmm10[0] = full sum
    vaddsd  %xmm10, %xmm11, %xmm11        # add scalar remainder

    vmulsd  %xmm8, %xmm11, %xmm11         # * alpha
    vmovsd  (%r10,%rbx,8), %xmm4          # w[i]
    vaddsd  %xmm11, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)

    incq    %rbx
    jmp     .Lstep4_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
