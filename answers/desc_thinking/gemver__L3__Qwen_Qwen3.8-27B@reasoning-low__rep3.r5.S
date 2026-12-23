.code64
.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V ABI:
#   %rdi=n, %xmm0=alpha, %xmm1=beta, %rsi=A, %rdx=u1, %rcx=v1, %r8=u2, %r9=v2
#   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    # After 6 pushes (48) + sub 32, original stack args are at:
    #   [rsp+88]=w, [rsp+96]=x, [rsp+104]=y, [rsp+112]=z
    # Local slots:
    #   [rsp+0]=v2, [rsp+8]=alpha, [rsp+16]=beta

    movq   %r9, (%rsp)              # save v2
    movsd  %xmm0, 8(%rsp)          # save alpha
    movsd  %xmm1, 16(%rsp)         # save beta
    movq   %rdi, %rbx              # rbx = n
    movq   %rsi, %r12              # r12 = A
    movq   88(%rsp), %r13          # r13 = w
    movq   96(%rsp), %r14          # r14 = x
    movq   104(%rsp), %r15         # r15 = y
    movq   112(%rsp), %rbp         # rbp = z
    # %rsi=u1, %rdx=v1, %rcx=u2 still in registers for phase 1

    # ================================================================
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    movq   %rbx, %rax              # rax = n
    xorq   %rdi, %rdi              # i = 0

.Lp1_outer:
    cmpq   %rdi, %rax
    jge    .Lp1_done

    vbroadcastsd (%rsi,%rdi,8), %ymm0   # ymm0 = u1[i] broadcast
    vbroadcastsd (%rcx,%rdi,8), %ymm1   # ymm1 = u2[i] broadcast

    movq   %rdi, %r8
    imulq  %rbx, %r8                # r8 = i * n
    salq   $3, %r8                  # r8 = i * n * 8
    addq   %r12, %r8               # r8 = &A[i*n]

    movq   %rdx, %r9                # r9 = v1
    movq   (%rsp), %r10             # r10 = v2

    movq   %rbx, %r11
    shrq   $3, %r11                # r11 = n/8

.Lp1_vec:
    testq  %r11, %r11
    je     .Lp1_tail
    vmovupd (%r9), %ymm2            # v1[j..j+7]
    vmovupd (%r10), %ymm3           # v2[j..j+7]
    vmulpd  %ymm0, %ymm2, %ymm2    # u1[i] * v1_vec
    vmulpd  %ymm1, %ymm3, %ymm3    # u2[i] * v2_vec
    vaddpd  %ymm3, %ymm2, %ymm2    # sum
    vaddpd  (%r8), %ymm2, %ymm2    # A += sum
    vmovupd %ymm2, (%r8)
    addq   $64, %r8
    addq   $64, %r9
    addq   $64, %r10
    decq   %r11
    jmp    .Lp1_vec

.Lp1_tail:
    movq   %rbx, %r11
    andq   $7, %r11                # n % 8

.Lp1_tail_loop:
    testq  %r11, %r11
    je     .Lp1_next_row
    vmovsd  (%r9), %xmm2
    vmovsd  (%r10), %xmm3
    vmulpd  %xmm0, %xmm2, %xmm2
    vmulpd  %xmm1, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  (%r8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    addq   $8, %r8
    addq   $8, %r9
    addq   $8, %r10
    decq   %r11
    jmp    .Lp1_tail_loop

.Lp1_next_row:
    incq   %rdi
    jmp    .Lp1_outer
.Lp1_done:

    # ================================================================
    # Phase 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    # ================================================================
    movq   %rbx, %rax              # rax = n
    xorq   %rdi, %rdi              # column offset = 0

.Lp2_outer:
    movq   %rax, %rsi
    subq   %rdi, %rsi
    cmpq   $8, %rsi
    jl     .Lp2_scalar

    # --- Vector: 8 columns at once ---
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0

    movq   %rdi, %r8
    salq   $3, %r8
    addq   %r12, %r8             # r8 = &A[0*n + rdi]

    movq   %rbx, %r9
    salq   $3, %r9               # r9 = row stride = n*8

    movq   %r15, %r10            # r10 = y
    movq   %rbx, %rcx            # rcx = n

.Lp2_vec:
    testq  %rcx, %rcx
    je     .Lp2_vec_done
    vmovupd    (%r8), %ymm1       # A[j*n+rdi .. rdi+7]
    vbroadcastsd (%r10), %ymm2   # y[j]
    vmulpd     %ymm1, %ymm2, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    addq   %r9, %r8
    addq   $8, %r10
    decq   %rcx
    jmp    .Lp2_vec

.Lp2_vec_done:
    # x[rdi..rdi+7] += beta * acc + z[rdi..rdi+7]
    movq   %rdi, %r8
    salq   $3, %r8
    addq   %r14, %r8             # r8 = &x[rdi]

    movq   %rdi, %r9
    salq   $3, %r9
    addq   %rbp, %r9             # r9 = &z[rdi]

    movsd  16(%rsp), %xmm1       # beta
    vbroadcastsd %xmm1, %ymm1
    vmulpd   %ymm0, %ymm1, %ymm1  # beta * acc
    vaddpd   (%r8), %ymm1, %ymm1 # + x
    vaddpd   (%r9), %ymm1, %ymm1 # + z
    vmovupd  %ymm1, (%r8)

    addq   $8, %rdi
    jmp    .Lp2_outer

.Lp2_scalar:
    cmpq   %rdi, %rax
    jge    .Lp2_done

    # --- Scalar: one column at a time ---
    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0

    movq   %rdi, %r8
    salq   $3, %r8
    addq   %r12, %r8            # &A[0*n + rdi]

    movq   %rbx, %r9
    salq   $3, %r9
    movq   %r15, %r10           # y
    movq   %rbx, %rcx

.Lp2_s_inner:
    testq  %rcx, %rcx
    je     .Lp2_s_done
    vmovsd  (%r8), %xmm1
    vmulsd  (%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq   %r9, %r8
    addq   $8, %r10
    decq   %rcx
    jmp    .Lp2_s_inner

.Lp2_s_done:
    movq   %rdi, %r8
    salq   $3, %r8
    addq   %r14, %r8            # &x[rdi]

    movq   %rdi, %r9
    salq   $3, %r9
    addq   %rbp, %r9            # &z[rdi]

    vmulsd  16(%rsp), %xmm0, %xmm1  # beta * acc
    vaddsd  (%r8), %xmm1, %xmm1     # x[rdi] + beta*acc
    vaddsd  (%r9), %xmm1, %xmm1     # + z[rdi]
    vmovsd  %xmm1, (%r8)

    incq   %rdi
    jmp    .Lp2_scalar
.Lp2_done:

    # ================================================================
    # Phase 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i*n + j] * x[j]
    # ================================================================
    movq   %rbx, %rax
    xorq   %rdi, %rdi            # row index

.Lp3_outer:
    cmpq   %rdi, %rax
    jge    .Lp3_done

    vxorpd %ymm0, %ymm0, %ymm0   # vector acc
    vxorpd %xmm1, %xmm1, %xmm1   # scalar tail acc

    movq   %rdi, %r8
    imulq  %rbx, %r8
    salq   $3, %r8
    addq   %r12, %r8            # r8 = &A[i*n]

    movq   %r14, %r9            # r9 = x
    movq   %rbx, %rcx
    shrq   $3, %rcx             # n/8

.Lp3_vec:
    testq  %rcx, %rcx
    je     .Lp3_tail
    vmovupd (%r8), %ymm2        # A[i*n+j .. j+7]
    vmovupd (%r9), %ymm3       # x[j..j+7]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq   $64, %r8
    addq   $64, %r9
    decq   %rcx
    jmp    .Lp3_vec

.Lp3_tail:
    movq   %rbx, %rcx
    andq   $7, %rcx

.Lp3_tail_loop:
    testq  %rcx, %rcx
    je     .Lp3_tail_done
    vmovsd  (%r8), %xmm2
    vmulsd  (%r9), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq   $8, %r8
    addq   $8, %r9
    decq   %rcx
    jmp    .Lp3_tail_loop

.Lp3_tail_done:
    # Horizontal sum of ymm0 (8 doubles) -> scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd     %xmm0, %xmm2, %xmm0
    vshufpd    $0xB1, %xmm0, %xmm1
    vaddpd     %xmm0, %xmm1, %xmm0
    vpermilpd  $1, %xmm0, %xmm1
    vaddsd     %xmm1, %xmm0, %xmm0
    vaddsd     %xmm1, %xmm0, %xmm0    # add scalar tail

    # w[i] += alpha * total
    movq   %rdi, %r8
    salq   $3, %r8
    addq   %r13, %r8            # &w[i]

    vmulsd  8(%rsp), %xmm0, %xmm2    # alpha * total
    vaddsd  (%r8), %xmm2, %xmm2      # w[i] + alpha*total
    vmovsd  %xmm2, (%r8)

    incq   %rdi
    jmp    .Lp3_outer
.Lp3_done:

    # Epilogue
    vzeroupper
    addq   $32, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

.section .note.GNU-stack,"",@progbits
