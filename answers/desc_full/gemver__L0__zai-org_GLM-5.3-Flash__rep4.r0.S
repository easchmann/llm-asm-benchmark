# gemver - x86-64 System V, GNU assembler (AT&T syntax)
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

.text
.p2align 4
.globl gemver
.type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r13 = n, rbp = A, rbx = u1, r14 = v1, r12 = u2
    movq    %rdi, %r13
    movq    %rcx, %rbp
    movq    %r8,  %rbx
    movq    %r9,  %r14
    movq    56(%rsp), %r12            # u2
    # stack args after 6 pushes: v2=64, w=72, x=80, y=88, z=96

    # alpha stays in %xmm0, beta stays in %xmm1 throughout.

# ------------------------------------------------------------------
# Pass 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    xorq    %rax, %rax
.Lp1row:
    cmpq    %r13, %rax
    jge     .Lp1done
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row i
    vbroadcastsd (%rbx,%rax,8), %xmm2 # u1[i]
    vbroadcastsd (%r12,%rax,8), %xmm3 # u2[i]
    movq    %r14, %rdx                # v1 pointer
    movq    64(%rsp), %rdi            # v2 pointer
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp1tail
.Lp1vec:
    vmulpd  (%rdx), %xmm2, %xmm6      # u1[i]*v1[j..j+3]
    vmulpd  (%rdi), %xmm3, %xmm7      # u2[i]*v2[j..j+3]
    vaddpd  %xmm7, %xmm6, %xmm6
    vaddpd  (%rsi), %xmm6, %xmm6      # A + u1v1 + u2v2
    vmovupd %xmm6, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lp1vec
.Lp1tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp1next
.Lp1sca:
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  (%rdi), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  (%rsi), %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp1sca
.Lp1next:
    incq    %rax
    jmp     .Lp1row
.Lp1done:

# ------------------------------------------------------------------
# Pass 2: x[i] = x[i] + beta * sum_j A[j][i] * y[j]
# Reordered as: for j: for i: x[i] += beta * A[j][i] * y[j]
# (each x[i] still accumulates in increasing j order)
# ------------------------------------------------------------------
    movq    80(%rsp), %rbx            # x
    movq    88(%rsp), %r14            # y
    xorq    %rdx, %rdx                # j
.Lp2j:
    cmpq    %r13, %rdx
    jge     .Lp2done
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row j
    vbroadcastsd (%r14,%rdx,8), %xmm3 # y[j]
    movq    %rbx, %r15                # x pointer
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp2tail
.Lp2vec:
    vmulpd  (%rsi), %xmm1, %xmm4      # beta * A[j][i..i+3]
    vmulpd  %xmm3, %xmm4, %xmm4       # * y[j]
    vaddpd  (%r15), %xmm4, %xmm4      # + x[i..i+3]
    vmovupd %xmm4, (%r15)
    addq    $32, %rsi
    addq    $32, %r15
    decq    %rcx
    jnz     .Lp2vec
.Lp2tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp2next
.Lp2sca:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r15), %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp2sca
.Lp2next:
    incq    %rdx
    jmp     .Lp2j
.Lp2done:

# ------------------------------------------------------------------
# Pass 3: x[i] = x[i] + z[i]
# ------------------------------------------------------------------
    movq    %rbx, %rsi                # x
    movq    96(%rsp), %rdx            # z
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp3tail
.Lp3vec:
    vmovupd (%rsi), %xmm4
    vaddpd  (%rdx), %xmm4, %xmm4
    vmovupd %xmm4, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lp3vec
.Lp3tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp3done
.Lp3sca:
    vmovsd  (%rsi), %xmm4
    vaddsd  (%rdx), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lp3sca
.Lp3done:

# ------------------------------------------------------------------
# Pass 4: w[i] = w[i] + alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
    movq    72(%rsp), %rdx            # w
    xorq    %rax, %rax                # i
.Lp4i:
    cmpq    %r13, %rax
    jge     .Ldone
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi       # A row i
    movq    %rbx, %r15                # x pointer
    vxorps  %xmm6, %xmm6, %xmm6       # accumulator
    movq    %r13, %rcx
    shrq    $2, %rcx
    jz      .Lp4tail
.Lp4vec:
    vmovupd (%r15), %xmm5
    vmulpd  (%rsi), %xmm5, %xmm5
    vaddpd  %xmm5, %xmm6, %xmm6
    addq    $32, %rsi
    addq    $32, %r15
    decq    %rcx
    jnz     .Lp4vec
.Lp4tail:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Lp4hsum
.Lp4sca:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%r15), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp4sca
.Lp4hsum:
    vunpckhpd %xmm6, %xmm6, %xmm7     # high lane
    vaddsd  %xmm7, %xmm6, %xmm6       # horizontal sum
    vmulsd  %xmm0, %xmm6, %xmm6       # * alpha
    vaddsd  (%rdx), %xmm6, %xmm6      # + w[i]
    vmovsd  %xmm6, (%rdx)
    addq    $8, %rdx
    incq    %rax
    jmp     .Lp4i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
